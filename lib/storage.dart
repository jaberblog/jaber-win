import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'image_utils.dart';
import 'models.dart';

class Storage {
  late Directory root;
  late Directory imagesDir;

  Future<void> init() async {
    final base = await getApplicationSupportDirectory();
    final sep = Platform.pathSeparator;
    root = Directory('${base.path}${sep}data');
    imagesDir = Directory('${root.path}${sep}images');
    await imagesDir.create(recursive: true);
  }

  File _file(String name) => File('${root.path}${Platform.pathSeparator}$name');

  Future<Settings> loadSettings() async {
    try {
      final f = _file('settings.json');
      if (await f.exists()) {
        return Settings.fromJson(
          jsonDecode(await f.readAsString()) as Map<String, dynamic>,
        );
      }
    } catch (_) {}
    return Settings.initial();
  }

  Future<void> saveSettings(Settings s) async {
    await _file('settings.json').writeAsString(jsonEncode(s.toJson()));
  }

  Future<List<Conversation>> loadConversations() async {
    try {
      final f = _file('conversations.json');
      if (await f.exists()) {
        final list = jsonDecode(await f.readAsString()) as List;
        return list
            .map((e) => Conversation.fromJson(e as Map<String, dynamic>))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<void> saveConversations(List<Conversation> list) async {
    await _file('conversations.json')
        .writeAsString(jsonEncode(list.map((c) => c.toJson()).toList()));
  }

  Future<Attachment> saveImage(Uint8List raw) async {
    final prepared = await prepareImage(raw);
    final id = newId();
    final path =
        '${imagesDir.path}${Platform.pathSeparator}$id.${extFor(prepared.mime)}';
    await File(path).writeAsBytes(prepared.bytes);
    return Attachment(id: id, mime: prepared.mime, path: path);
  }

  Future<void> deleteImage(Attachment a) async {
    try {
      await File(a.path).delete();
    } catch (_) {}
  }
}
