import 'dart:convert';

import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';

String _en(String s) {
  const fa = '۰۱۲۳۴۵۶۷۸۹';
  const ar = '٠١٢٣٤٥٦٧٨٩';
  var o = s.replaceAll('٫', '.').replaceAll(',', '.');
  for (var i = 0; i < 10; i++) {
    o = o.replaceAll(fa[i], '$i').replaceAll(ar[i], '$i');
  }
  return o.trim();
}

class SettingsDialog extends StatefulWidget {
  const SettingsDialog({super.key, required this.app});
  final AppState app;

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late Settings s;
  bool showKey = false;

  @override
  void initState() {
    super.initState();
    s = Settings.fromJson(
      jsonDecode(jsonEncode(widget.app.settings.toJson()))
          as Map<String, dynamic>,
    );
  }

  Profile get p => s.active;

  void _add() {
    final np = Profile(id: newId(), name: 'پروفایل ${s.profiles.length + 1}');
    setState(() {
      s.profiles.add(np);
      s.activeId = np.id;
    });
  }

  void _delete() {
    if (s.profiles.length < 2) return;
    setState(() {
      s.profiles.removeWhere((x) => x.id == s.activeId);
      s.activeId = s.profiles.first.id;
    });
  }

  Future<void> _save() async {
    await widget.app.applySettings(s);
    if (mounted) Navigator.pop(context);
  }

  Widget _gap() => const SizedBox(height: 14);

  @override
  Widget build(BuildContext context) {
    final id = p.id;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 760),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 12, 4),
              child: Row(
                children: [
                  Text(
                    'تنظیمات',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'پروفایل فعال',
                              border: OutlineInputBorder(),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                isExpanded: true,
                                isDense: true,
                                value: s.activeId,
                                items: [
                                  for (final x in s.profiles)
                                    DropdownMenuItem(
                                      value: x.id,
                                      child: Text(x.name),
                                    ),
                                ],
                                onChanged: (v) => setState(
                                  () => s.activeId = v ?? s.activeId,
                                ),
                              ),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'پروفایل جدید',
                          icon: const Icon(Icons.add),
                          onPressed: _add,
                        ),
                        IconButton(
                          tooltip: 'حذف پروفایل',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: s.profiles.length > 1 ? _delete : null,
                        ),
                      ],
                    ),
                    _gap(),
                    TextFormField(
                      key: ValueKey('name-$id'),
                      initialValue: p.name,
                      decoration: const InputDecoration(
                        labelText: 'نام پروفایل',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => p.name = v,
                    ),
                    _gap(),
                    InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'نوع API',
                        border: OutlineInputBorder(),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<ApiKind>(
                          isExpanded: true,
                          isDense: true,
                          value: p.kind,
                          items: [
                            for (final k in ApiKind.values)
                              DropdownMenuItem(value: k, child: Text(k.label)),
                          ],
                          onChanged: (v) =>
                              setState(() => p.kind = v ?? p.kind),
                        ),
                      ),
                    ),
                    _gap(),
                    TextFormField(
                      key: ValueKey('base-$id'),
                      initialValue: p.baseUrl,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: 'آدرس پایه (اختیاری)',
                        hintText: p.kind.defaultBase,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (v) => p.baseUrl = v,
                    ),
                    _gap(),
                    TextFormField(
                      key: ValueKey('key-$id-$showKey'),
                      initialValue: p.apiKey,
                      obscureText: !showKey,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: 'کلید API',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          icon: Icon(
                            showKey ? Icons.visibility_off : Icons.visibility,
                          ),
                          onPressed: () => setState(() => showKey = !showKey),
                        ),
                      ),
                      onChanged: (v) => p.apiKey = v,
                    ),
                    _gap(),
                    TextFormField(
                      key: ValueKey('model-$id'),
                      initialValue: p.model,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: 'نام مدل',
                        hintText: p.kind.modelHint,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (v) => p.model = v.trim(),
                    ),
                    _gap(),
                    TextFormField(
                      key: ValueKey('sys-$id'),
                      initialValue: p.systemPrompt,
                      minLines: 2,
                      maxLines: 5,
                      decoration: const InputDecoration(
                        labelText: 'پرامپت سیستم (اختیاری)',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => p.systemPrompt = v,
                    ),
                    _gap(),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            key: ValueKey('temp-$id'),
                            initialValue: p.temperature?.toString() ?? '',
                            textDirection: TextDirection.ltr,
                            decoration: const InputDecoration(
                              labelText: 'Temperature (خالی = پیش‌فرض)',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (v) =>
                                p.temperature = double.tryParse(_en(v)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            key: ValueKey('max-$id'),
                            initialValue: p.maxTokens?.toString() ?? '',
                            textDirection: TextDirection.ltr,
                            decoration: const InputDecoration(
                              labelText: 'Max tokens (خالی = پیش‌فرض)',
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (v) =>
                                p.maxTokens = int.tryParse(_en(v)),
                          ),
                        ),
                      ],
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Divider(),
                    ),
                    TextFormField(
                      initialValue: s.proxy,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'پروکسی HTTP (اختیاری)',
                        hintText: '127.0.0.1:10809',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => s.proxy = v,
                    ),
                    _gap(),
                    TextFormField(
                      initialValue: s.memory,
                      minLines: 3,
                      maxLines: 6,
                      decoration: const InputDecoration(
                        labelText: 'حافظه (چیزهایی که مدل همیشه باید درباره‌ی تو بداند)',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (v) => s.memory = v,
                    ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('انصراف'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: _save, child: const Text('ذخیره')),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
