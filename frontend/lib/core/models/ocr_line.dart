class OcrLine {
  const OcrLine({
    required this.text,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  double get width => right - left;
  double get height => bottom - top;

  Map<String, dynamic> toJson() {
    return {
      'text': text,
      'left': left,
      'top': top,
      'right': right,
      'bottom': bottom,
    };
  }
}
