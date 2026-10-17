class MedicineOcrParseResult {
  const MedicineOcrParseResult({
    required this.batchNo,
    required this.expiryMonth,
    required this.expiryYear,
    required this.mrp,
    required this.confidence,
  });

  final String? batchNo;
  final int? expiryMonth;
  final int? expiryYear;
  final double? mrp;
  final double confidence;

  bool get isConfident {
    return confidence >= 0.75 &&
        batchNo != null &&
        expiryMonth != null &&
        expiryYear != null &&
        mrp != null;
  }

  Map<String, dynamic> toResultJson() {
    return {
      'batch_no': batchNo,
      'expiry_month': expiryMonth,
      'expiry_year': expiryYear,
      'mrp': mrp,
    };
  }
}

class MedicineOcrParser {
  MedicineOcrParseResult parse(String rawText) {
    final text = _normalize(rawText);
    final lines = text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();

    final mrp = _extractMrp(text);
    final dates = _extractDates(text);
    final expiry = dates.isEmpty
        ? null
        : dates.reduce((a, b) => _dateValue(a) >= _dateValue(b) ? a : b);
    final batchNo = _extractBatchNo(lines, dates);

    var score = 0.0;
    if (batchNo != null) score += 0.30;
    if (expiry != null) score += 0.35;
    if (mrp != null) score += 0.35;

    return MedicineOcrParseResult(
      batchNo: batchNo,
      expiryMonth: expiry?.month,
      expiryYear: expiry?.year,
      mrp: mrp,
      confidence: score,
    );
  }

  String _normalize(String rawText) {
    return rawText
        .toUpperCase()
        .replaceAll('INR', 'RS')
        .replaceAll(RegExp(r'[|]'), '1')
        .replaceAll(RegExp(r'[^\S\r\n]+'), ' ')
        .trim();
  }

  double? _extractMrp(String text) {
    final mrpLine = RegExp(
      r'(?:M\.?\s*R\.?\s*P\.?|MRP|RS\.?)\s*(?:RS\.?)?\s*([0-9O]{1,5}\s*[\.:,]\s*[0-9O]{1,2}|[0-9O]{1,5})',
    ).firstMatch(text);
    final rawValue = mrpLine?.group(1);
    if (rawValue == null) {
      return null;
    }
    return _toDouble(rawValue);
  }

  List<_OcrDate> _extractDates(String text) {
    final dates = <_OcrDate>[];
    final monthPattern = _monthNames.keys.join('|');

    for (final match in RegExp(r'\b(' + monthPattern + r')[\.\-/ ]*([0-9O]{4})\b').allMatches(text)) {
      final month = _monthNames[match.group(1)];
      final year = _toYear(match.group(2));
      if (month != null && year != null) {
        dates.add(_OcrDate(month, year));
      }
    }

    for (final match in RegExp(r'\b([0-9O]{1,2})[\-/\.]([0-9O]{2,4})\b').allMatches(text)) {
      final month = int.tryParse(_digitsOnly(match.group(1)!));
      final year = _toYear(match.group(2));
      if (month != null && month >= 1 && month <= 12 && year != null) {
        dates.add(_OcrDate(month, year));
      }
    }

    return dates;
  }

  String? _extractBatchNo(List<String> lines, List<_OcrDate> dates) {
    final dateTokens = <String>{};
    for (final date in dates) {
      dateTokens.add(date.year.toString());
      dateTokens.add(date.month.toString().padLeft(2, '0'));
    }

    final candidates = <String>[];
    for (final line in lines) {
      for (final match in RegExp(r'\b[A-Z0-9]{5,14}\b').allMatches(line)) {
        final token = match.group(0)!;
        if (_looksLikeBatch(token, dateTokens)) {
          candidates.add(token);
        }
      }
    }

    if (candidates.isEmpty) {
      return null;
    }

    candidates.sort((a, b) => _batchScore(b).compareTo(_batchScore(a)));
    return candidates.first;
  }

  bool _looksLikeBatch(String token, Set<String> dateTokens) {
    if (dateTokens.contains(token)) return false;
    if (RegExp(r'^\d{4}$').hasMatch(token)) return false;
    if (RegExp(r'^\d{1,3}$').hasMatch(token)) return false;
    if (_monthNames.containsKey(token)) return false;
    if (token.contains('TABLET') ||
        token.contains('TAX') ||
        token.contains('EXP') ||
        token.contains('MRP')) {
      return false;
    }

    final hasDigit = RegExp(r'\d').hasMatch(token);
    final hasLetter = RegExp(r'[A-Z]').hasMatch(token);
    return hasDigit && hasLetter;
  }

  int _batchScore(String token) {
    var score = token.length;
    if (RegExp(r'^\d+[A-Z]+$').hasMatch(token)) score += 8;
    if (RegExp(r'[A-Z]+\d+').hasMatch(token)) score += 4;
    return score;
  }

  double? _toDouble(String rawValue) {
    final cleaned = rawValue
        .replaceAll('O', '0')
        .replaceAll(',', '.')
        .replaceAll(':', '.')
        .replaceAll(RegExp(r'\s+'), '');
    return double.tryParse(cleaned);
  }

  int? _toYear(String? rawValue) {
    if (rawValue == null) return null;
    final digits = _digitsOnly(rawValue);
    if (digits.length == 2) {
      return 2000 + int.parse(digits);
    }
    if (digits.length == 4) {
      return int.tryParse(digits);
    }
    return null;
  }

  String _digitsOnly(String value) {
    return value.replaceAll('O', '0').replaceAll(RegExp(r'\D'), '');
  }

  int _dateValue(_OcrDate date) => date.year * 100 + date.month;
}

class _OcrDate {
  const _OcrDate(this.month, this.year);

  final int month;
  final int year;
}

const _monthNames = {
  'JAN': 1,
  'J4N': 1,
  'FEB': 2,
  'FEE': 2,
  'FE8': 2,
  'REE': 2,
  'MAR': 3,
  'APR': 4,
  'MAY': 5,
  'JUN': 6,
  'JUL': 7,
  'AUG': 8,
  'SEP': 9,
  '5EP': 9,
  'OCT': 10,
  '0CT': 10,
  '0C7': 10,
  'NOV': 11,
  'DEC': 12,
};
