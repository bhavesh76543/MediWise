class InvoiceRow {
  const InvoiceRow({
    required this.rowNumber,
    required this.cells,
  });

  final int rowNumber;
  final List<String> cells;

  Map<String, dynamic> toJson() {
    return {
      'row': rowNumber,
      'cells': cells,
    };
  }
}
