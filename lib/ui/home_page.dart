import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pasteboard/pasteboard.dart';

import '../app_state.dart';
import '../models.dart';
import 'settings_dialog.dart';
import 'widgets.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.app});
  final AppState app;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  AppState get app => widget.app;

  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  bool _stick = true;

  @override
  void initState() {
    super.initState();
    app.addListener(_afterChange);
    _scroll.addListener(() {
      if (_scroll.hasClients) {
        final pos = _scroll.position;
        _stick = pos.maxScrollExtent - pos.pixels < 120;
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!app.profile.hasKey) _openSettings();
    });
  }

  @override
  void dispose() {
    app.removeListener(_afterChange);
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _afterChange() {
    if (!_stick) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _toast(String m) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(m), duration: const Duration(seconds: 3)),
    );
  }

  Future<void> _openSettings() => showDialog<void>(
    context: context,
    builder: (_) => SettingsDialog(app: app),
  );

  Future<bool> _confirm(String text) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('خیر'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('بله'),
          ),
        ],
      ),
    );
    return r ?? false;
  }

  void _insertText(String t) {
    final text = _input.text;
    final sel = _input.selection;
    final start = sel.isValid ? sel.start : text.length;
    final end = sel.isValid ? sel.end : text.length;
    _input.value = _input.value.copyWith(
      text: text.replaceRange(start, end, t),
      selection: TextSelection.collapsed(offset: start + t.length),
    );
  }

  static const _imgExt = ['.png', '.jpg', '.jpeg', '.webp', '.gif', '.bmp'];

  /// چسباندن از کلیپ‌بورد. با Ctrl+V اول متن، بعد تصویر؛ با دکمه اول تصویر.
  Future<void> _paste({bool preferImage = false}) async {
    try {
      if (!preferImage) {
        final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
        if (t != null && t.isNotEmpty) {
          _insertText(t);
          return;
        }
      }
      final img = await Pasteboard.image;
      if (img != null && img.isNotEmpty) {
        await app.addPendingBytes(img);
        return;
      }
      var added = false;
      for (final f in await Pasteboard.files()) {
        final l = f.toLowerCase();
        if (_imgExt.any(l.endsWith)) {
          await app.addPendingBytes(await File(f).readAsBytes());
          added = true;
        }
      }
      if (added) return;
      if (preferImage) {
        final t = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
        if (t != null && t.isNotEmpty) {
          _insertText(t);
          return;
        }
        _toast('تصویری در کلیپ‌بورد نیست');
      }
    } catch (e) {
      _toast('خطا در چسباندن: $e');
    }
  }

  void _submit() {
    if (app.sending) return;
    if (_input.text.trim().isEmpty && app.pending.isEmpty) return;
    final t = _input.text;
    _input.clear();
    _stick = true;
    app.send(t);
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        return Scaffold(
          body: Row(
            children: [
              _sidebar(cs),
              const VerticalDivider(width: 1),
              Expanded(child: _chat(cs)),
            ],
          ),
        );
      },
    );
  }

  Widget _sidebar(ColorScheme cs) {
    return Container(
      width: 270,
      color: cs.surfaceContainerLow,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: app.sending ? null : app.newChat,
                icon: const Icon(Icons.add),
                label: const Text('گفتگوی جدید'),
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              itemCount: app.conversations.length,
              itemBuilder: (_, i) {
                final c = app.conversations[i];
                return ListTile(
                  dense: true,
                  selected: c.id == app.currentId,
                  title: Text(
                    c.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () {
                    _stick = true;
                    app.select(c.id);
                    _afterChange();
                  },
                  trailing: IconButton(
                    iconSize: 18,
                    tooltip: 'حذف',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () async {
                      if (await _confirm('این گفتگو حذف شود؟')) {
                        app.deleteConversation(c.id);
                      }
                    },
                  ),
                );
              },
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.settings),
            title: const Text('تنظیمات'),
            onTap: _openSettings,
          ),
        ],
      ),
    );
  }

  Widget _chat(ColorScheme cs) {
    final conv = app.current;
    final msgs = conv?.messages ?? const <ChatMessage>[];
    return Column(
      children: [
        Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: cs.outlineVariant)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  conv?.title ?? kNewTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              DropdownButton<String>(
                underline: const SizedBox.shrink(),
                value: app.settings.active.id,
                items: [
                  for (final p in app.settings.profiles)
                    DropdownMenuItem(
                      value: p.id,
                      child: Text(
                        p.model.isEmpty ? p.name : '${p.name} · ${p.model}',
                      ),
                    ),
                ],
                onChanged: app.sending ? null : (v) => app.setActiveProfile(v!),
              ),
            ],
          ),
        ),
        Expanded(
          child: msgs.isEmpty
              ? _empty(cs)
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  itemCount: msgs.length,
                  itemBuilder: (_, i) {
                    final m = msgs[i];
                    final last = i == msgs.length - 1;
                    return Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 820),
                        child: MessageTile(
                          msg: m,
                          isLast: last && m.role == 'assistant',
                          streaming: app.sending && last,
                          onRegenerate: app.regenerate,
                        ),
                      ),
                    );
                  },
                ),
        ),
        _composer(cs),
      ],
    );
  }

  Widget _empty(ColorScheme cs) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.auto_awesome, size: 48, color: cs.primary),
          const SizedBox(height: 12),
          Text(
            'چطور می‌تونم کمکت کنم؟',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            'برای ارسال تصویر، آن را کپی کن و Ctrl+V بزن',
            style: TextStyle(color: cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  Widget _composer(ColorScheme cs) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (app.pending.isNotEmpty)
                  SizedBox(
                    height: 84,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final a in app.pending)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                              end: 8,
                              top: 6,
                            ),
                            child: Stack(
                              children: [
                                ImageThumb(a, size: 72),
                                PositionedDirectional(
                                  top: 2,
                                  end: 2,
                                  child: InkWell(
                                    onTap: () => app.removePending(a),
                                    child: CircleAvatar(
                                      radius: 10,
                                      backgroundColor: cs.surface,
                                      child: const Icon(Icons.close, size: 12),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                CallbackShortcuts(
                  bindings: {
                    const SingleActivator(
                      LogicalKeyboardKey.keyV,
                      control: true,
                    ): () =>
                        _paste(),
                    const SingleActivator(LogicalKeyboardKey.enter): _submit,
                    const SingleActivator(LogicalKeyboardKey.numpadEnter):
                        _submit,
                  },
                  child: TextField(
                    controller: _input,
                    focusNode: _focus,
                    autofocus: true,
                    minLines: 1,
                    maxLines: 8,
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      hintText: 'پیام بنویس…  (Enter ارسال، Shift+Enter خط جدید، Ctrl+V تصویر)',
                    ),
                  ),
                ),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'چسباندن تصویر از کلیپ‌بورد',
                      icon: const Icon(Icons.image_outlined),
                      onPressed: () => _paste(preferImage: true),
                    ),
                    const Spacer(),
                    if (app.sending)
                      IconButton.filled(
                        tooltip: 'توقف',
                        icon: const Icon(Icons.stop),
                        onPressed: app.stop,
                      )
                    else
                      IconButton.filled(
                        tooltip: 'ارسال',
                        icon: const Icon(Icons.arrow_upward),
                        onPressed: _submit,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
