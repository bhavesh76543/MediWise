String _header(String value) => value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

List<String> _signature(List<String> row) {
  final result = row.map(_header).toList();
  while (result.isNotEmpty && result.last.isEmpty) { result.removeLast(); }
  return result;
}

Map<String, dynamic> reuseSupplierMapping(Map<String, dynamic> saved,
    Map<String, List<List<String>>> sheets, String currentSheet) {
  final rawHeaders = (saved['headers'] as List?)?.cast<String>() ?? <String>[];
  final expected = _signature(rawHeaders);
  if (saved['header_row'] == null || expected.isEmpty) {
    throw const FormatException('Previous mapping has no identifiable headers. Map columns manually.');
  }
  final sheet = sheets.containsKey(saved['sheet']) ? saved['sheet'] as String : currentSheet;
  final rows = sheets[sheet]!;
  final matches = <int>[];
  for (var index = 0; index < rows.length && index < 20; index++) {
    final actual = _signature(rows[index]);
    if (actual.length == expected.length && List.generate(actual.length, (i) => actual[i] == expected[i]).every((same) => same)) {
      matches.add(index);
    }
  }
  if (matches.length != 1) {
    throw const FormatException('Excel headers differ or are ambiguous. Review and map the columns manually.');
  }
  final columns = Map<String, dynamic>.from(saved['columns'] as Map);
  final indices = columns.values.toList();
  if (!{'medicine_name', 'quantity', 'rate', 'mrp'}.every(columns.containsKey) ||
      indices.any((value) => value is! int || value < 0 || value >= rows[matches.single].length) ||
      indices.toSet().length != indices.length) {
    throw const FormatException('Previous column mapping is invalid. Map columns manually.');
  }
  return {...saved, 'sheet': sheet, 'header_row': matches.single,
    'data_start_row': matches.single + 1, 'columns': columns};
}
