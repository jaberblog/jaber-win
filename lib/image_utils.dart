import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

class PreparedImage {
  PreparedImage(this.bytes, this.mime);
  final Uint8List bytes;
  final String mime;
}

String? sniffMime(Uint8List b) {
  if (b.length < 12) return null;
  if (b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47) {
    return 'image/png';
  }
  if (b[0] == 0xFF && b[1] == 0xD8) return 'image/jpeg';
  if (b[0] == 0x47 && b[1] == 0x49 && b[2] == 0x46) return 'image/gif';
  if (b[0] == 0x52 &&
      b[1] == 0x49 &&
      b[2] == 0x46 &&
      b[3] == 0x46 &&
      b[8] == 0x57 &&
      b[9] == 0x45 &&
      b[10] == 0x42 &&
      b[11] == 0x50) {
    return 'image/webp';
  }
  return null;
}

String extFor(String mime) => switch (mime) {
  'image/jpeg' => 'jpg',
  'image/gif' => 'gif',
  'image/webp' => 'webp',
  _ => 'png',
};

/// تصویر را برای ارسال به API آماده می‌کند:
/// فرمت‌های ناشناخته (مثلاً BMP کلیپ‌بورد) به PNG تبدیل می‌شوند
/// و تصاویر خیلی بزرگ کوچک می‌شوند.
Future<PreparedImage> prepareImage(Uint8List raw) async {
  final mime = sniffMime(raw);
  final codec = await ui.instantiateImageCodec(raw);
  final frame = await codec.getNextFrame();
  final w = frame.image.width;
  final h = frame.image.height;
  final maxSide = math.max(w, h);

  if (mime != null && maxSide <= 2048 && raw.length < 3500000) {
    return PreparedImage(raw, mime);
  }

  ui.Image out = frame.image;
  if (maxSide > 1600) {
    final scale = 1600 / maxSide;
    final c2 = await ui.instantiateImageCodec(
      raw,
      targetWidth: (w * scale).round(),
      targetHeight: (h * scale).round(),
    );
    out = (await c2.getNextFrame()).image;
  }
  final data = await out.toByteData(format: ui.ImageByteFormat.png);
  if (data == null) throw Exception('تبدیل تصویر ناموفق بود');
  return PreparedImage(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    'image/png',
  );
}
