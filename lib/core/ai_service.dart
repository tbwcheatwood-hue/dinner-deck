import 'dart:convert';

import 'package:http/http.dart' as http;

import '../data/models.dart';

/// Optional client for a local OpenAI-compatible server (LM Studio, Ollama).
/// The app never needs it. No key leaves the device.
class AiService {
  const AiService();

  Future<List<String>> listModels(AiConfig config) async {
    final response = await http
        .get(
          _uri(config, 'models'),
          headers: {
            if (config.apiKey.isNotEmpty)
              'Authorization': 'Bearer ${config.apiKey}',
          },
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) {
      throw AiException('Server returned ${response.statusCode}.');
    }
    final body = jsonDecode(response.body);
    final data = body is Map && body['data'] is List
        ? body['data'] as List
        : [];
    return [
      for (final entry in data)
        if (entry is Map && entry['id'] != null) entry['id'].toString(),
    ];
  }

  Future<String> ask(AiConfig config, String prompt) async {
    final response = await http
        .post(
          _uri(config, 'chat/completions'),
          headers: {
            'Content-Type': 'application/json',
            if (config.apiKey.isNotEmpty)
              'Authorization': 'Bearer ${config.apiKey}',
          },
          body: jsonEncode({
            'model': config.model,
            'temperature': 0.7,
            'messages': [
              {
                'role': 'system',
                'content':
                    'You are a practical home-cooking helper. Be brief and specific.',
              },
              {'role': 'user', 'content': prompt},
            ],
          }),
        )
        .timeout(const Duration(seconds: 60));
    if (response.statusCode != 200) {
      throw AiException('Server returned ${response.statusCode}.');
    }
    final body = jsonDecode(response.body);
    final choices = body is Map ? body['choices'] : null;
    if (choices is List && choices.isNotEmpty) {
      final message = choices.first is Map ? choices.first['message'] : null;
      final content = message is Map ? message['content'] : null;
      if (content is String && content.trim().isNotEmpty) return content.trim();
    }
    throw AiException('The server sent no message.');
  }

  String _base(AiConfig config) {
    var base = config.baseUrl.trim();
    if (base.endsWith('/')) base = base.substring(0, base.length - 1);
    if (!base.endsWith('/v1') && !base.contains('/v1/')) base = '$base/v1';
    return base;
  }

  Uri _uri(AiConfig config, String path) => Uri.parse('${_base(config)}/$path');
}

class AiException implements Exception {
  const AiException(this.message);
  final String message;

  @override
  String toString() => message;
}
