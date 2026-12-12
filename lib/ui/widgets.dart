import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';

import '../models.dart';

/// جهت متن را از اولین حرف مشخص می‌کند (فارسی/عربی = RTL، لاتین = LTR)
TextDirection dirOf(String s) {
  for (final r in s.runes) {
    if ((r >= 0x0590 && r <= 0x08FF) || (r >= 0xFB1D && r <= 0xFEFF)) {
      return TextDirection.rtl;
    }
    if ((r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A)) {
      return TextDirection.ltr;
    }
  }
  return TextDirection.rtl;
}

class ImageThumb extends StatelessWidget {
  const ImageThumb(this.att, {super.key, this.size = 160});
  final Attachment att;
  final double size;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => showDialog<void>(
        context: context,
        builder: (_) => Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000, maxHeight: 800),
            child: InteractiveViewer(child: Image.file(File(att.path))),
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.file(
          File(att.path),
          height: size,
          fit: BoxFit.cover,
          cacheHeight: (size * 2).round(),
          errorBuilder: (_, __, ___) => SizedBox(
            height: size,
            width: size,
            child: const Icon(Icons.broken_image),
          ),
        ),
      ),
    );
  }
}

class MessageTile extends StatelessWidget {
  const MessageTile({
    super.key,
    required this.msg,
    required this.streaming,
    required this.isLast,
    required this.onRegenerate,
  });

  final ChatMessage msg;
  final bool streaming;
  final bool isLast;
  final VoidCallback onRegenerate;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    if (msg.role == 'user') {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 8),
          constraints: const BoxConstraints(maxWidth: 620),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cs.primaryContainer,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (msg.images.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [for (final a in msg.images) ImageThumb(a)],
                ),
              if (msg.images.isNotEmpty && msg.text.isNotEmpty)
                const SizedBox(height: 8),
              if (msg.text.isNotEmpty)
                Directionality(
                  textDirection: dirOf(msg.text),
                  child: SelectableText(
                    msg.text,
                    style: TextStyle(color: cs.onPrimaryContainer, height: 1.5),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    Widget body;
    if (msg.text.isEmpty && msg.images.isEmpty && streaming) {
      body = const Padding(
        padding: EdgeInsets.all(8),
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    } else if (msg.error) {
      body = Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cs.errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: SelectableText(
          msg.text,
          style: TextStyle(color: cs.onErrorContainer, height: 1.5),
        ),
      );
    } else if (msg.text.isNotEmpty) {
      body = Directionality(
        textDirection: dirOf(msg.text),
        child: MarkdownBody(data: msg.text, selectable: true),
      );
    } else {
      body = const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: cs.tertiaryContainer,
            child: Icon(
              Icons.auto_awesome,
              size: 16,
              color: cs.onTertiaryContainer,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (msg.images.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final a in msg.images) ImageThumb(a, size: 280),
                      ],
                    ),
                  ),
                body,
                if (!streaming)
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'کپی',
                        iconSize: 18,
                        icon: const Icon(Icons.copy),
                        onPressed: () =>
                            Clipboard.setData(ClipboardData(text: msg.text)),
                      ),
                      if (isLast)
                        IconButton(
                          tooltip: 'تولید دوباره',
                          iconSize: 18,
                          icon: const Icon(Icons.refresh),
                          onPressed: onRegenerate,
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
