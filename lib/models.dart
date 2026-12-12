import 'dart:convert';
import 'dart:io';
import 'dart:math';

String newId() =>
    '${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(9999)}';

const kNewTitle = 'گفتگوی جدید';

enum ApiKind { openai, anthropic, gemini }

extension ApiKindX on ApiKind {
  String get label => switch (this) {
    ApiKind.openai => 'سازگار با OpenAI (OpenAI, OpenRouter, DeepSeek, ...)',
    ApiKind.anthropic => 'Anthropic (Claude)',
    ApiKind.gemini => 'Google Gemini',
  };

  String get defaultBase => switch (this) {
    ApiKind.openai => 'https://api.openai.com/v1',
    ApiKind.anthropic => 'https://api.anthropic.com',
    ApiKind.gemini => 'https://generativelanguage.googleapis.com/v1beta',
  };

  String get modelHint => switch (this) {
    ApiKind.openai => 'gpt-4o',
    ApiKind.anthropic => 'claude-sonnet-5-5',
    ApiKind.gemini => 'gemini-2.5-flash',
  };
}

class Profile {
  Profile({
    required this.id,
    this.name = 'پیش‌فرض',
    this.kind = ApiKind.openai,
    this.baseUrl = '',
    this.apiKey = '',
    this.model = '',
    this.systemPrompt = '',
    this.temperature,
    this.maxTokens,
  });

  String id;
  String name;
  ApiKind kind;
  String baseUrl;
  String apiKey;
  String model;
  String systemPrompt;
  double? temperature;
  int? maxTokens;

  bool get hasKey => apiKey.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'kind': kind.name,
    'baseUrl': baseUrl,
    'apiKey': apiKey,
    'model': model,
    'systemPrompt': systemPrompt,
    'temperature': temperature,
    'maxTokens': maxTokens,
  };

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
    id: (j['id'] as String?) ?? newId(),
    name: (j['name'] as String?) ?? 'پروفایل',
    kind: ApiKind.values.firstWhere(
      (k) => k.name == j['kind'],
      orElse: () => ApiKind.openai,
    ),
    baseUrl: (j['baseUrl'] as String?) ?? '',
    apiKey: (j['apiKey'] as String?) ?? '',
    model: (j['model'] as String?) ?? '',
    systemPrompt: (j['systemPrompt'] as String?) ?? '',
    temperature: (j['temperature'] as num?)?.toDouble(),
    maxTokens: (j['maxTokens'] as num?)?.toInt(),
  );
}

class Settings {
  Settings({
    required this.profiles,
    required this.activeId,
    this.proxy = '',
    this.memory = '',
  });

  List<Profile> profiles;
  String activeId;
  String proxy;
  String memory;

  factory Settings.initial() {
    final p = Profile(id: newId());
    return Settings(profiles: [p], activeId: p.id);
  }

  Profile get active => profiles.firstWhere(
    (p) => p.id == activeId,
    orElse: () => profiles.first,
  );

  Map<String, dynamic> toJson() => {
    'profiles': profiles.map((p) => p.toJson()).toList(),
    'activeId': activeId,
    'proxy': proxy,
    'memory': memory,
  };

  factory Settings.fromJson(Map<String, dynamic> j) {
    final list = ((j['profiles'] as List?) ?? [])
        .map((e) => Profile.fromJson(e as Map<String, dynamic>))
        .toList();
    if (list.isEmpty) return Settings.initial();
    return Settings(
      profiles: list,
      activeId: (j['activeId'] as String?) ?? list.first.id,
      proxy: (j['proxy'] as String?) ?? '',
      memory: (j['memory'] as String?) ?? '',
    );
  }
}

class Attachment {
  Attachment({required this.id, required this.mime, required this.path});

  final String id;
  final String mime;
  final String path;

  Future<String> toBase64() async =>
      base64Encode(await File(path).readAsBytes());

  Map<String, dynamic> toJson() => {'id': id, 'mime': mime, 'path': path};

  factory Attachment.fromJson(Map<String, dynamic> j) => Attachment(
    id: j['id'] as String,
    mime: j['mime'] as String,
    path: j['path'] as String,
  );
}

class ChatMessage {
  ChatMessage({
    required this.id,
    required this.role,
    this.text = '',
    List<Attachment>? images,
    this.error = false,
    DateTime? time,
  }) : images = images ?? [],
       time = time ?? DateTime.now();

  final String id;
  final String role; // 'user' | 'assistant'
  String text;
  final List<Attachment> images;
  bool error;
  final DateTime time;

  Map<String, dynamic> toJson() => {
    'id': id,
    'role': role,
    'text': text,
    'images': images.map((a) => a.toJson()).toList(),
    'error': error,
    'time': time.toIso8601String(),
  };

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
    id: j['id'] as String,
    role: j['role'] as String,
    text: (j['text'] as String?) ?? '',
    images: ((j['images'] as List?) ?? [])
        .map((e) => Attachment.fromJson(e as Map<String, dynamic>))
        .toList(),
    error: (j['error'] as bool?) ?? false,
    time: DateTime.tryParse((j['time'] as String?) ?? ''),
  );
}

class Conversation {
  Conversation({
    required this.id,
    this.title = kNewTitle,
    DateTime? updated,
    List<ChatMessage>? messages,
  }) : updated = updated ?? DateTime.now(),
       messages = messages ?? [];

  final String id;
  String title;
  DateTime updated;
  final List<ChatMessage> messages;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'updated': updated.toIso8601String(),
    'messages': messages.map((m) => m.toJson()).toList(),
  };

  factory Conversation.fromJson(Map<String, dynamic> j) => Conversation(
    id: j['id'] as String,
    title: (j['title'] as String?) ?? kNewTitle,
    updated: DateTime.tryParse((j['updated'] as String?) ?? ''),
    messages: ((j['messages'] as List?) ?? [])
        .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
        .toList(),
  );
}
