import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'models.dart';

class ApiException implements Exception {
  ApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

class ApiChunk {
  ApiChunk.text(this.text) : image = null, imageMime = null;
  ApiChunk.image(this.image, this.imageMime) : text = null;

  final String? text;
  final Uint8List? image;
  final String? imageMime;
}

class ApiClient {
  ApiClient({required this.profile, required this.system});

  final Profile profile;
  final String system;

  /// کلاینت HTTP با پشتیبانی از پروکسی (مثلاً 127.0.0.1:10809)
  static http.Client makeClient(String proxy) {
    final hc = HttpClient()..connectionTimeout = const Duration(seconds: 30);
    final px = proxy.trim();
    if (px.isNotEmpty) {
      hc.findProxy = (uri) => 'PROXY $px';
    }
    return IOClient(hc);
  }

  String get _base {
    var b = profile.baseUrl.trim();
    if (b.isEmpty) b = profile.kind.defaultBase;
    while (b.endsWith('/')) {
      b = b.substring(0, b.length - 1);
    }
    return b;
  }

  Stream<ApiChunk> stream(
    http.Client client,
    List<ChatMessage> history,
  ) async* {
    if (!profile.hasKey) {
      throw ApiException('کلید API تنظیم نشده است. از بخش تنظیمات وارد کنید.');
    }
    if (profile.model.trim().isEmpty) {
      throw ApiException('نام مدل تنظیم نشده است.');
    }

    final req = await _build(history);
    final resp = await client.send(req).timeout(const Duration(seconds: 90));
    final ctype = resp.headers['content-type'] ?? '';

    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      final body = await resp.stream.bytesToString();
      throw ApiException(_errorText(resp.statusCode, body));
    }

    // بعضی سرویس‌ها stream را نادیده می‌گیرند و JSON کامل برمی‌گردانند
    if (!ctype.contains('text/event-stream')) {
      final body = await resp.stream.bytesToString();
      dynamic j;
      try {
        j = jsonDecode(body);
      } catch (_) {
        throw ApiException('پاسخ نامعتبر از سرور:\n$body');
      }
      for (final c in _parse(j, full: true)) {
        yield c;
      }
      return;
    }

    final lines = resp.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      if (!line.startsWith('data:')) continue;
      final payload = line.substring(5).trim();
      if (payload.isEmpty || payload == '[DONE]') continue;
      dynamic j;
      try {
        j = jsonDecode(payload);
      } catch (_) {
        continue;
      }
      for (final c in _parse(j)) {
        yield c;
      }
    }
  }

  Future<http.Request> _build(List<ChatMessage> history) async {
    final p = profile;
    final model = p.model.trim();
    final headers = <String, String>{'Content-Type': 'application/json'};
    late Uri uri;
    late Map<String, dynamic> body;

    switch (p.kind) {
      case ApiKind.openai:
        uri = Uri.parse('$_base/chat/completions');
        headers['Authorization'] = 'Bearer ${p.apiKey.trim()}';
        final msgs = <Map<String, dynamic>>[];
        if (system.isNotEmpty) msgs.add({'role': 'system', 'content': system});
        for (final m in history) {
          if (m.role == 'user') {
            if (m.images.isEmpty) {
              msgs.add({'role': 'user', 'content': m.text});
            } else {
              final parts = <Map<String, dynamic>>[];
              if (m.text.isNotEmpty) {
                parts.add({'type': 'text', 'text': m.text});
              }
              for (final a in m.images) {
                parts.add({
                  'type': 'image_url',
                  'image_url': {
                    'url': 'data:${a.mime};base64,${await a.toBase64()}',
                  },
                });
              }
              msgs.add({'role': 'user', 'content': parts});
            }
          } else {
            msgs.add({'role': 'assistant', 'content': m.text});
          }
        }
        body = {
          'model': model,
          'stream': true,
          'messages': msgs,
          if (p.temperature != null) 'temperature': p.temperature,
          if (p.maxTokens != null) 'max_tokens': p.maxTokens,
        };
        break;

      case ApiKind.anthropic:
        uri = Uri.parse('$_base/v1/messages');
        headers['x-api-key'] = p.apiKey.trim();
        headers['anthropic-version'] = '2023-06-01';
        final msgs = <Map<String, dynamic>>[];
        for (final m in history) {
          if (m.role == 'user') {
            final content = <Map<String, dynamic>>[];
            for (final a in m.images) {
              content.add({
                'type': 'image',
                'source': {
                  'type': 'base64',
                  'media_type': a.mime,
                  'data': await a.toBase64(),
                },
              });
            }
            if (m.text.isNotEmpty) {
              content.add({'type': 'text', 'text': m.text});
            }
            msgs.add({'role': 'user', 'content': content});
          } else {
            msgs.add({'role': 'assistant', 'content': m.text});
          }
        }
        body = {
          'model': model,
          'max_tokens': p.maxTokens ?? 4096,
          'stream': true,
          'messages': msgs,
          if (system.isNotEmpty) 'system': system,
          if (p.temperature != null) 'temperature': p.temperature,
        };
        break;

      case ApiKind.gemini:
        uri = Uri.parse('$_base/models/$model:streamGenerateContent?alt=sse');
        headers['x-goog-api-key'] = p.apiKey.trim();
        final contents = <Map<String, dynamic>>[];
        for (final m in history) {
          final parts = <Map<String, dynamic>>[];
          if (m.role == 'user') {
            for (final a in m.images) {
              parts.add({
                'inlineData': {'mimeType': a.mime, 'data': await a.toBase64()},
              });
            }
          }
          if (m.text.isNotEmpty) parts.add({'text': m.text});
          contents.add({
            'role': m.role == 'user' ? 'user' : 'model',
            'parts': parts,
          });
        }
        final gen = <String, dynamic>{
          if (p.temperature != null) 'temperature': p.temperature,
          if (p.maxTokens != null) 'maxOutputTokens': p.maxTokens,
          // مدل‌های تولید تصویر (مثل gemini-2.5-flash-image)
          if (model.contains('image')) 'responseModalities': ['TEXT', 'IMAGE'],
        };
        body = {
          'contents': contents,
          if (system.isNotEmpty)
            'systemInstruction': {
              'parts': [
                {'text': system},
              ],
            },
          if (gen.isNotEmpty) 'generationConfig': gen,
        };
        break;
    }

    return http.Request('POST', uri)
      ..headers.addAll(headers)
      ..body = jsonEncode(body);
  }

  Iterable<ApiChunk> _parse(dynamic j, {bool full = false}) sync* {
    if (j is! Map) return;

    if (j['error'] != null) {
      throw ApiException(_msgOf(j['error']) ?? j['error'].toString());
    }

    switch (profile.kind) {
      case ApiKind.openai:
        final choices = j['choices'];
        if (choices is List && choices.isNotEmpty && choices[0] is Map) {
          final c = choices[0] as Map;
          final d = full ? c['message'] : c['delta'];
          final content = d is Map ? d['content'] : null;
          if (content is String && content.isNotEmpty) {
            yield ApiChunk.text(content);
          }
        }
        break;

      case ApiKind.anthropic:
        if (full) {
          final content = j['content'];
          if (content is List) {
            for (final b in content) {
              if (b is Map && b['type'] == 'text' && b['text'] is String) {
                yield ApiChunk.text(b['text'] as String);
              }
            }
          }
        } else {
          final t = j['type'];
          if (t == 'content_block_delta') {
            final d = j['delta'];
            if (d is Map && d['type'] == 'text_delta' && d['text'] is String) {
              yield ApiChunk.text(d['text'] as String);
            }
          }
        }
        break;

      case ApiKind.gemini:
        final block = (j['promptFeedback'] is Map)
            ? (j['promptFeedback'] as Map)['blockReason']
            : null;
        if (block != null) {
          throw ApiException('درخواست توسط مدل مسدود شد: $block');
        }
        final cands = j['candidates'];
        if (cands is List && cands.isNotEmpty && cands[0] is Map) {
          final content = (cands[0] as Map)['content'];
          final parts = content is Map ? content['parts'] : null;
          if (parts is List) {
            for (final p in parts) {
              if (p is! Map || p['thought'] == true) continue;
              if (p['text'] is String) yield ApiChunk.text(p['text'] as String);
              final inl = p['inlineData'] ?? p['inline_data'];
              if (inl is Map && inl['data'] is String) {
                yield ApiChunk.image(
                  base64Decode(inl['data'] as String),
                  (inl['mimeType'] ?? inl['mime_type'] ?? 'image/png')
                      as String,
                );
              }
            }
          }
        }
        break;
    }
  }

  String? _msgOf(dynamic e) {
    if (e is String) return e;
    if (e is Map && e['message'] is String) return e['message'] as String;
    return null;
  }

  String _errorText(int code, String body) {
    var msg = body;
    try {
      final j = jsonDecode(body);
      if (j is Map) msg = _msgOf(j['error'] ?? j) ?? body;
    } catch (_) {}
    if (msg.length > 600) msg = '${msg.substring(0, 600)}…';
    final hint = switch (code) {
      401 || 403 => ' (کلید API یا دسترسی را بررسی کنید)',
      404 => ' (آدرس پایه یا نام مدل را بررسی کنید)',
      429 => ' (محدودیت نرخ یا اعتبار حساب)',
      _ => '',
    };
    return 'خطای $code: $msg$hint';
  }
}
