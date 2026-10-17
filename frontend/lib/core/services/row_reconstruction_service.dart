import '../models/invoice_row.dart';
import '../models/ocr_line.dart';

class RowReconstructionService {
  List<InvoiceRow> reconstructRows(List<OcrLine> lines) {
    if (lines.isEmpty) {
      return const [];
    }

    final sortedLines = List<OcrLine>.of(lines)
      ..sort((a, b) => a.top.compareTo(b.top));

    const rowThreshold = 15.0;
    final groupedRows = <List<OcrLine>>[];
    var currentRow = <OcrLine>[];
    var currentTop = sortedLines.first.top;

    for (final line in sortedLines) {
      if ((line.top - currentTop).abs() <= rowThreshold) {
        currentRow.add(line);
      } else {
        groupedRows.add(currentRow);
        currentRow = [line];
        currentTop = line.top;
      }
    }

    if (currentRow.isNotEmpty) {
      groupedRows.add(currentRow);
    }

    return [
      for (var i = 0; i < groupedRows.length; i++)
        InvoiceRow(
          rowNumber: i + 1,
          cells: (groupedRows[i]..sort((a, b) => a.left.compareTo(b.left)))
              .map((line) => line.text)
              .toList(),
        ),
    ];
  }
}
