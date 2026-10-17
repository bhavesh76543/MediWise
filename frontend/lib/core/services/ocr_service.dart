import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import '../models/ocr_line.dart';

class OcrResult {
  const OcrResult({
    required this.rawText,
    required this.lines,
  });

  final String rawText;
  final List<OcrLine> lines;
}

class OcrService {
  Future<String> recognizeTextFromImagePath(String imagePath) async {
    final result = await recognizeDetailedTextFromImagePath(imagePath);
    return result.rawText;
  }

  Future<OcrResult> recognizeDetailedTextFromImagePath(String imagePath) async {
    final textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final inputImage = InputImage.fromFilePath(imagePath);
      final recognizedText = await textRecognizer.processImage(inputImage);
      final lines = <OcrLine>[];
      for (final block in recognizedText.blocks) {
        for (final line in block.lines) {
          final box = line.boundingBox;
          lines.add(
            OcrLine(
              text: line.text,
              left: box.left,
              top: box.top,
              right: box.right,
              bottom: box.bottom,
            ),
          );
        }
      }
      return OcrResult(rawText: recognizedText.text, lines: lines);
    } finally {
      await textRecognizer.close();
    }
  }
}
