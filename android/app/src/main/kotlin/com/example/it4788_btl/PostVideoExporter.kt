package com.example.it4788_btl

import android.content.Context
import android.media.MediaExtractor
import android.media.MediaFormat
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.Presentation
import androidx.media3.transformer.*
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

// One export per engine. The picker file is read-only, even on cancellation.
@UnstableApi
class PostVideoExporter(private val context: Context, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "sqb.post_video")
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private var job: Job? = null

    private class Job(val id: String, val result: MethodChannel.Result) {
        var transformer: Transformer? = null
        var output: File? = null
    }

    init {
        channel.setMethodCallHandler { call, result ->
            val id = call.argument<String>("id")
            val current = job
            when (call.method) {
                "exportMP4" -> {
                    val path = call.argument<String>("path")
                    if (id == null || path == null || current != null) {
                        result.error("busy", null, null)
                    } else {
                        val task = Job(id, result)
                        job = task
                        val input = File(path)
                        worker.execute {
                            val probe = runCatching { inspect(input) }.getOrNull()
                            main.post {
                                if (job === task) {
                                    when {
                                        probe == null -> fail(task, "format")
                                        probe.durationUs !in 1_000_000L..10_000_000L -> fail(task, "duration")
                                        probe.ready -> finish(task, null)
                                        else -> start(task, input, probe.height)
                                    }
                                }
                            }
                        }
                    }
                }
                "progress" -> {
                    val holder = ProgressHolder()
                    val available = current?.id == id &&
                        current?.transformer?.getProgress(holder) == Transformer.PROGRESS_STATE_AVAILABLE
                    result.success(if (available) holder.progress else null)
                }
                "cancel" -> {
                    if (current != null && current.id == id) fail(current, "cancelled")
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private data class Probe(val durationUs: Long, val height: Int, val ready: Boolean)

    private fun inspect(input: File): Probe {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(input.absolutePath)
            var video: MediaFormat? = null
            var compatibleAudio = true
            for (index in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(index)
                val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
                if (mime.startsWith("video/") && video == null) video = format
                if (mime.startsWith("audio/") && mime != MimeTypes.AUDIO_AAC) compatibleAudio = false
            }
            val track = requireNotNull(video)
            val height = track.getInteger(MediaFormat.KEY_HEIGHT)
            val width = track.getInteger(MediaFormat.KEY_WIDTH)
            require(height > 0 && width > 0)
            val target = minOf(height, if (height > width) 1280 else 720)
            val ready = input.extension.equals("mp4", true) && input.length() <= 10L * 1024 * 1024 &&
                compatibleAudio && track.getString(MediaFormat.KEY_MIME) == MimeTypes.VIDEO_H264
            return Probe(track.getLong(MediaFormat.KEY_DURATION), target, ready)
        } finally {
            extractor.release()
        }
    }

    private fun start(task: Job, input: File, height: Int) {
        try {
            val output = File.createTempFile("sqb-export-", ".mp4", context.cacheDir)
            task.output = output
            val encoder = DefaultEncoderFactory.Builder(context)
                .setRequestedVideoEncoderSettings(VideoEncoderSettings.Builder().setBitrate(3_500_000).build())
                .build()
            val transformer = Transformer.Builder(context)
                .setEncoderFactory(encoder)
                .setVideoMimeType(MimeTypes.VIDEO_H264)
                .setAudioMimeType(MimeTypes.AUDIO_AAC)
                .addListener(object : Transformer.Listener {
                    override fun onCompleted(composition: Composition, exportResult: ExportResult) {
                        if (output.length() in 1L..10L * 1024 * 1024) finish(task, output.path)
                        else fail(task, "size")
                    }
                    override fun onError(composition: Composition, exportResult: ExportResult, exportException: ExportException) {
                        fail(task, "export")
                    }
                }).build()
            task.transformer = transformer
            val item = EditedMediaItem.Builder(MediaItem.fromUri(Uri.fromFile(input)))
                .setEffects(Effects(emptyList(), listOf(Presentation.createForHeight(height))))
                .build()
            transformer.start(item, output.path)
        } catch (_: Exception) {
            fail(task, "export")
        }
    }

    private fun finish(task: Job, path: String?) {
        if (job !== task) return
        job = null
        task.result.success(path)
    }

    private fun fail(task: Job, code: String) {
        if (job !== task) return
        job = null
        runCatching { task.transformer?.cancel() }
        task.output?.delete()
        task.result.error(code, null, null)
    }

    fun dispose() {
        channel.setMethodCallHandler(null)
        job?.let { fail(it, "cancelled") }
        worker.shutdownNow()
    }
}
