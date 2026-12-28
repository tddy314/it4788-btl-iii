package com.example.it4788_btl

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import androidx.core.content.FileProvider
import android.content.Intent
import java.io.File

class MainActivity : FlutterActivity() {
    private var postVideo: PostVideoExporter? = null

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        postVideo?.dispose()
        postVideo = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        postVideo = PostVideoExporter(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sqb.device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "info" -> result.success(mapOf(
                        "model" to "${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL}",
                        "os" to android.os.Build.VERSION.RELEASE
                    ))
                    "close" -> {
                        result.success(null)
                        finishAndRemoveTask()
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sqb.lecturer_documents")
            .setMethodCallHandler { call, result ->
                if (call.method != "open") {
                    result.notImplemented()
                } else {
                    try {
                        val uri = android.net.Uri.parse(call.argument<String>("url") ?: "")
                        require(uri.scheme == "https" && !uri.host.isNullOrEmpty() && uri.userInfo == null)
                        startActivity(Intent(Intent.ACTION_VIEW, uri).addCategory(Intent.CATEGORY_BROWSABLE))
                        result.success(null)
                    } catch (_: Exception) {
                        result.error("DOCUMENT_OPEN", "Không mở được tài liệu.", null)
                    }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "sqb.notification_sounds")
            .setMethodCallHandler { call, result ->
                if (call.method != "uri") {
                    result.notImplemented()
                } else {
                    try {
                        val path = call.argument<String>("path") ?: throw IllegalArgumentException()
                        val file = File(path).canonicalFile
                        val root = File(filesDir, "notification-sounds").canonicalPath + File.separator
                        require(file.path.startsWith(root) && file.isFile)
                        val uri = FileProvider.getUriForFile(this, "$packageName.notification_sounds", file)
                        grantUriPermission("com.android.systemui", uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        result.success(uri.toString())
                    } catch (_: Exception) {
                        result.error("SOUND_FILE", "Không thể dùng tệp âm thanh này.", null)
                    }
                }
            }
    }
}
