import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'api_client.dart';
import 'models.dart';
import 'storage.dart';

class AppState extends ChangeNotifier {
  AppState(this.storage);

  final Storage storage;
  Settings settings = Settings.initial();
  List<Conversation> conversations = [];
  String? currentId;
  final List<Attachment> pending = [];
  bool sending = false;

  http.Client? _client;
  bool _stopped = false;

  Profile get profile => settings.active;

  Conversation? get current {
    for (final c in conversations) {
      if (c.id == currentId) return c;
    }
    return null;
  }

  Future<void> load() async {
    settings = await storage.loadSettings();
    conversations = await storage.loadConversations();
    conversations.sort((a, b) => b.updated.compareTo(a.updated));
  }

  // ---------- تنظیمات ----------
  Future<void> applySettings(Settings s) async {
    settings = s;
    await storage.saveSettings(s);
    notifyListeners();
  }

  Future<void> setActiveProfile(String id) async {
    settings.activeId = id;
    await storage.saveSettings(settings);
    notifyListeners();
  }

  // ---------- گفتگوها ----------
  void newChat() {
    if (sending) return;
    currentId = null;
    _clearPending();
    notifyListeners();
  }

  void select(String id) {
    if (sending) return;
    currentId = id;
    notifyListeners();
  }

  Future<void> deleteConversation(String id) async {
    if (sending && id == currentId) return;
    final idx = conversations.indexWhere((c) => c.id == id);
    if (idx < 0) return;
    for (final m in conversations[idx].messages) {
      for (final a in m.images) {
        await storage.deleteImage(a);
      }
    }
    conversations.removeAt(idx);
    if (currentId == id) currentId = null;
    await storage.saveConversations(conversations);
    notifyListeners();
  }

  // ---------- تصویر ----------
  Future<void> addPendingBytes(Uint8List bytes) async {
    if (pending.length >= 6) {
      throw Exception('حداکثر ۶ تصویر در هر پیام');
    }
    final att = await storage.saveImage(bytes);
    pending.add(att);
    notifyListeners();
  }

  Future<void> removePending(Attachment a) async {
    pending.remove(a);
    await storage.deleteImage(a);
    notifyListeners();
  }

  void _clearPending() {
    for (final a in pending) {
      storage.deleteImage(a);
    }
    pending.clear();
  }

  // ---------- ارسال ----------
  Future<void> send(String text) async {
    text = text.trim();
    if (sending || (text.isEmpty && pending.isEmpty)) return;

    var conv = current;
    if (conv == null) {
      conv = Conversation(id: newId());
      conversations.insert(0, conv);
      currentId = conv.id;
    }
    conv.messages.add(
      ChatMessage(
        id: newId(),
        role: 'user',
        text: text,
        images: List.of(pending),
      ),
    );
    pending.clear();
    if (conv.title == kNewTitle) {
      final t = text.replaceAll('\n', ' ');
      conv.title = t.isEmpty
          ? 'تصویر'
          : (t.length > 40 ? '${t.substring(0, 40)}…' : t);
    }
    conv.updated = DateTime.now();
    await _generate(conv);
  }

  Future<void> regenerate() async {
    final conv = current;
    if (conv == null || sending) return;
    while (conv.messages.isNotEmpty && conv.messages.last.role == 'assistant') {
      final m = conv.messages.removeLast();
      for (final a in m.images) {
        await storage.deleteImage(a);
      }
    }
    if (conv.messages.isEmpty) return;
    await _generate(conv);
  }

  void stop() {
    _stopped = true;
    _client?.close();
  }

  List<ChatMessage> _history(Conversation c) {
    var l = c.messages
        .where(
          (m) =>
              !m.error &&
              (m.text.isNotEmpty || (m.role == 'user' && m.images.isNotEmpty)),
        )
        .toList();
    if (l.length > 40) l = l.sublist(l.length - 40);
    while (l.isNotEmpty && l.first.role != 'user') {
      l.removeAt(0);
    }
    return l;
  }

  String _system(Profile p) {
    final sb = StringBuffer();
    if (p.systemPrompt.trim().isNotEmpty) sb.writeln(p.systemPrompt.trim());
    if (settings.memory.trim().isNotEmpty) {
      if (sb.isNotEmpty) sb.writeln();
      sb.writeln('اطلاعاتی که کاربر خواسته همیشه درباره‌اش بدانی:');
      sb.writeln(settings.memory.trim());
    }
    return sb.toString().trim();
  }

  String _friendly(Object e) {
    if (e is ApiException) return e.message;
    if (e is TimeoutException) {
      return 'زمان پاسخ‌دهی تمام شد. اینترنت یا پروکسی را بررسی کنید.';
    }
    if (e is SocketException ||
        e is HandshakeException ||
        e is http.ClientException) {
      return 'اتصال به سرور برقرار نشد. اینترنت، پروکسی یا آدرس پایه را بررسی کنید.\n($e)';
    }
    return e.toString();
  }

  Future<void> _generate(Conversation conv) async {
    final p = profile;
    final history = _history(conv);
    final reply = ChatMessage(id: newId(), role: 'assistant');
    conv.messages.add(reply);
    sending = true;
    _stopped = false;
    notifyListeners();

    final client = ApiClient.makeClient(settings.proxy);
    _client = client;
    var lastNotify = DateTime.fromMillisecondsSinceEpoch(0);

    try {
      final api = ApiClient(profile: p, system: _system(p));
      await for (final chunk in api.stream(client, history)) {
        if (chunk.text != null) reply.text += chunk.text!;
        if (chunk.image != null) {
          reply.images.add(await storage.saveImage(chunk.image!));
        }
        final now = DateTime.now();
        if (now.difference(lastNotify).inMilliseconds > 60) {
          lastNotify = now;
          notifyListeners();
        }
      }
      if (reply.text.isEmpty && reply.images.isEmpty) {
        reply.text = '(پاسخ خالی دریافت شد)';
        reply.error = true;
      }
    } catch (e) {
      if (_stopped) {
        if (reply.text.isEmpty && reply.images.isEmpty) {
          reply.text = '(متوقف شد)';
          reply.error = true;
        }
      } else {
        final msg = _friendly(e);
        reply.error = true;
        reply.text = reply.text.isEmpty ? msg : '${reply.text}\n\n⚠️ $msg';
      }
    } finally {
      client.close();
      _client = null;
      sending = false;
      conv.updated = DateTime.now();
      await storage.saveConversations(conversations);
      notifyListeners();
    }
  }
}
