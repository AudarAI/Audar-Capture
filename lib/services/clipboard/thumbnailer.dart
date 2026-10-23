import 'dart:typed_data';
import 'dart:ui' as ui;

/// [Thumbnailer] on the engine's image codecs: decodes [png] at most
/// [maxEdge] px on its longest edge and re-encodes it as PNG. An image that
/// is already small enough comes back unchanged.
Future<Uint8List?> scalePng(Uint8List png, int maxEdge) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(png);
  final descriptor = await ui.ImageDescriptor.encoded(buffer);
  try {
    final w = descriptor.width, h = descriptor.height;
    if (w <= 0 || h <= 0) return null;
    if (w <= maxEdge && h <= maxEdge) return png;
    final scale = maxEdge / (w > h ? w : h);
    final codec = await descriptor.instantiateCodec(
      targetWidth: (w * scale).round().clamp(1, maxEdge),
      targetHeight: (h * scale).round().clamp(1, maxEdge),
    );
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
    frame.image.dispose();
    codec.dispose();
    return data?.buffer.asUint8List();
  } finally {
    descriptor.dispose();
    buffer.dispose();
  }
}
