import 'dart:math';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:mediapipe_vision/mediapipe_vision.dart';

class CameraFrameConverter {
  const CameraFrameConverter();

  VisionImage? toVisionImage(CameraImage image) {
    switch (image.format.group) {
      case ImageFormatGroup.bgra8888:
        return _fromBgra(image);
      case ImageFormatGroup.yuv420:
        return _fromYuv420(image);
      default:
        return null;
    }
  }

  VisionImage? _fromBgra(CameraImage image) {
    if (image.planes.isEmpty) {
      return null;
    }
    final plane = image.planes.first;
    return VisionImage.fromPixels(
      pixels: plane.bytes,
      width: image.width,
      height: image.height,
      format: VisionPixelFormat.bgra,
      bytesPerRow: plane.bytesPerRow,
    );
  }

  VisionImage? _fromYuv420(CameraImage image) {
    if (image.planes.length < 3) {
      return null;
    }
    final width = image.width;
    final height = image.height;

    final yPlane = image.planes[0];
    final uPlane = image.planes[1];
    final vPlane = image.planes[2];

    final rgba = Uint8List(width * height * 4);
    final yRowStride = yPlane.bytesPerRow;
    final uvRowStride = uPlane.bytesPerRow;
    final uvPixelStride = uPlane.bytesPerPixel ?? 1;

    var outIndex = 0;
    for (var y = 0; y < height; y++) {
      final uvRow = (y ~/ 2) * uvRowStride;
      final yRow = y * yRowStride;
      for (var x = 0; x < width; x++) {
        final yValue = yPlane.bytes[yRow + x] & 0xff;
        final uvIndex = uvRow + (x ~/ 2) * uvPixelStride;
        final uValue = uPlane.bytes[uvIndex] & 0xff;
        final vValue = vPlane.bytes[uvIndex] & 0xff;

        final yFloat = yValue.toDouble();
        final uFloat = uValue.toDouble() - 128.0;
        final vFloat = vValue.toDouble() - 128.0;

        final r = (yFloat + 1.402 * vFloat).round();
        final g = (yFloat - 0.344136 * uFloat - 0.714136 * vFloat).round();
        final b = (yFloat + 1.772 * uFloat).round();

        rgba[outIndex++] = _clampU8(r);
        rgba[outIndex++] = _clampU8(g);
        rgba[outIndex++] = _clampU8(b);
        rgba[outIndex++] = 255;
      }
    }

    return VisionImage.fromPixels(
      pixels: rgba,
      width: width,
      height: height,
      format: VisionPixelFormat.rgba,
    );
  }

  int _clampU8(int value) => min(255, max(0, value));
}

