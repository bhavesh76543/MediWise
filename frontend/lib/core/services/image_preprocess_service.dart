import 'dart:io';
import 'dart:math';

import 'package:image/image.dart' as img;

class PreprocessedImage {
  const PreprocessedImage({
    required this.contrastPath,
  });

  final String contrastPath;
}

class ImagePreprocessService {
  Future<PreprocessedImage> enhanceForOcr(
    String imagePath, {
    double brightness = 1.02,
  }) async {
    final sourceBytes = await File(imagePath).readAsBytes();
    final decoded = img.decodeImage(sourceBytes);
    if (decoded == null) {
      throw Exception('Could not read image for preprocessing');
    }

    var image = img.copyResize(
      decoded,
      width: min(decoded.width * 2, 2200),
      interpolation: img.Interpolation.cubic,
    );
    image = img.grayscale(image);
    image = img.adjustColor(image, contrast: 1.18, brightness: brightness);
    image = _sharpen(image);

    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final contrastFile = File(
      '${Directory.systemTemp.path}/mediwise_contrast_$timestamp.png',
    );
    await contrastFile.writeAsBytes(img.encodePng(image), flush: true);

    return PreprocessedImage(
      contrastPath: contrastFile.path,
    );
  }

  img.Image _sharpen(img.Image image) {
    final output = img.Image(width: image.width, height: image.height);
    for (var y = 0; y < image.height; y++) {
      for (var x = 0; x < image.width; x++) {
        if (x == 0 || y == 0 || x == image.width - 1 || y == image.height - 1) {
          final pixel = image.getPixel(x, y);
          output.setPixelRgba(x, y, pixel.r, pixel.g, pixel.b, pixel.a);
          continue;
        }

        final center = image.getPixel(x, y).r.toInt() * 5;
        final left = image.getPixel(x - 1, y).r.toInt();
        final right = image.getPixel(x + 1, y).r.toInt();
        final top = image.getPixel(x, y - 1).r.toInt();
        final bottom = image.getPixel(x, y + 1).r.toInt();
        final value = (center - left - right - top - bottom).clamp(0, 255);
        output.setPixelRgba(x, y, value, value, value, 255);
      }
    }
    return output;
  }
}
