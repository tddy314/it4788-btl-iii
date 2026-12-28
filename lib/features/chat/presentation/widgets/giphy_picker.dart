import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../models/chat_message.dart';

class GiphyPicker extends StatefulWidget {
  const GiphyPicker({super.key});
  @override
  State<GiphyPicker> createState() => _GiphyPickerState();
}

class _GiphyPickerState extends State<GiphyPicker> {
  static const key = String.fromEnvironment('GIPHY_API_KEY');
  final client = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 12),
    ),
  );
  List<String>? urls;
  String? error;
  int epoch = 0;
  @override
  void initState() {
    super.initState();
    if (key.isEmpty) {
      error = 'Bản cài này chưa cấu hình khóa GIPHY.';
    } else {
      search('');
    }
  }

  @override
  void dispose() {
    client.close(force: true);
    super.dispose();
  }

  Future<void> search(String query) async {
    if (key.isEmpty) return;
    final request = ++epoch;
    setState(() {
      urls = null;
      error = null;
    });
    try {
      final q = query.trim();
      final response = await client.get<Map<String, dynamic>>(
        'https://api.giphy.com/v1/gifs/${q.isEmpty ? 'trending' : 'search'}',
        queryParameters: {
          'api_key': key,
          'limit': 24,
          'rating': 'pg',
          if (q.isNotEmpty) 'q': q,
        },
      );
      final results = <String>[];
      for (final row in response.data!['data'] as List) {
        final image = row['images']?['fixed_height'];
        final url = image?['url'];
        final size = int.tryParse('${image?['size']}') ?? 0;
        if (url is String && isGiphyUrl(url) && size > 0 && size <= 4194304) {
          results.add(url);
        }
      }
      if (mounted && request == epoch) setState(() => urls = results);
    } catch (_) {
      if (mounted && request == epoch) {
        setState(() => error = 'Không tải được GIF. Hãy thử lại.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: FractionallySizedBox(
      heightFactor: .8,
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.all(12),
            child: Text('Powered by GIPHY'),
          ),
          TextField(
            enabled: key.isNotEmpty,
            onSubmitted: search,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Tìm GIF',
            ),
          ),
          Expanded(
            child: error != null
                ? Center(child: Text(error!))
                : urls == null
                ? const Center(child: CircularProgressIndicator())
                : urls!.isEmpty
                ? const Center(child: Text('Không tìm thấy GIF phù hợp.'))
                : GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          crossAxisSpacing: 4,
                          mainAxisSpacing: 4,
                        ),
                    itemCount: urls!.length,
                    itemBuilder: (context, i) {
                      final url = urls![i];
                      return InkWell(
                        onTap: () => Navigator.pop(context, url),
                        child: Image.network(
                          url,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) =>
                              const Icon(Icons.broken_image_outlined),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    ),
  );
}
