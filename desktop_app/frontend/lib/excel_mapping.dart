import 'dart:io';

import 'package:excel_community/excel_community.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

const _fields = <String, String>{
  'medicine_name': 'Medicine name',
  'batch_no': 'Batch number',
  'expiry_date': 'Expiry date',
  'quantity': 'Quantity',
  'rate': 'Purchase rate',
  'mrp': 'MRP',
};
const _requiredFields = {'medicine_name', 'quantity', 'rate', 'mrp'};

String _columnLetter(int index) {
  var number = index + 1;
  var label = '';
  while (number > 0) {
    number--;
    label = String.fromCharCode(65 + number % 26) + label;
    number ~/= 26;
  }
  return label;
}

Map<String, List<List<String>>> _readPreview(String path) {
  final workbook = Excel.decodeBytes(File(path).readAsBytesSync());
  return {
    for (final entry in workbook.tables.entries)
      entry.key: entry.value.rows.take(20).map((row) =>
          row.map((cell) => cell?.displayText.trim() ?? '').toList()).toList(),
  };
}

Future<Map<String, dynamic>?> showExcelMapping(
    BuildContext context, String path) async {
  final size = await File(path).length();
  if (size == 0 || size > 20 * 1024 * 1024) {
    throw Exception('Choose a non-empty Excel file up to 20 MB');
  }
  final sheets = await compute(_readPreview, path);
  if (!context.mounted) return null;
  if (sheets.isEmpty || sheets.values.every((rows) => rows.isEmpty)) {
    throw Exception('No rows found in this workbook');
  }
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (_) => _ExcelMappingDialog(sheets: sheets),
  );
}

class _ExcelMappingDialog extends StatefulWidget {
  const _ExcelMappingDialog({required this.sheets});
  final Map<String, List<List<String>>> sheets;

  @override
  State<_ExcelMappingDialog> createState() => _ExcelMappingDialogState();
}

class _ExcelMappingDialogState extends State<_ExcelMappingDialog> {
  late String sheet = widget.sheets.entries.firstWhere(
      (entry) => entry.value.isNotEmpty).key;
  int headerRow = 0;
  final columns = <String, int?>{};
  String? error;

  List<List<String>> get rows => widget.sheets[sheet]!;
  int get columnCount => rows.fold<int>(
      0, (count, row) => row.length > count ? row.length : count);

  String _optionLabel(int index) {
    final heading = headerRow >= 0 && index < rows[headerRow].length
        ? rows[headerRow][index].trim()
        : '';
    return heading.isEmpty ? _columnLetter(index) : '${_columnLetter(index)} - $heading';
  }

  void _send() {
    if (_requiredFields.any((field) => columns[field] == null)) {
      setState(() => error = 'Map medicine name, quantity, purchase rate and MRP');
      return;
    }
    final selected = columns.values.whereType<int>().toList();
    if (selected.toSet().length != selected.length) {
      setState(() => error = 'Each Excel column can map to only one field');
      return;
    }
    Navigator.pop(context, {
      'sheet': sheet,
      'header_row': headerRow < 0 ? null : headerRow,
      'data_start_row': headerRow + 1,
      'columns': {for (final field in _fields.keys) if (columns[field] != null) field: columns[field]},
    });
  }

  @override
  Widget build(BuildContext context) {
    final visible = rows.length < 10 ? rows.length : 10;
    return AlertDialog(
      title: const Text('Map purchase columns'),
      content: SizedBox(width: 980, height: 590, child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: DropdownButtonFormField<String>(
              key: ValueKey(sheet),
              initialValue: sheet,
              decoration: const InputDecoration(labelText: 'Sheet'),
              items: widget.sheets.entries.where((entry) => entry.value.isNotEmpty)
                  .map((entry) => DropdownMenuItem(
                value: entry.key,
                child: Text(entry.key, overflow: TextOverflow.ellipsis))).toList(),
              onChanged: (value) => setState(() {
                sheet = value!;
                headerRow = 0;
                columns.clear();
                error = null;
              }),
            )),
            const SizedBox(width: 16),
            SizedBox(width: 190, child: DropdownButtonFormField<int>(
              key: ValueKey('$sheet:$headerRow'),
              initialValue: headerRow,
              decoration: const InputDecoration(labelText: 'Column names on'),
              items: [
                const DropdownMenuItem(value: -1, child: Text('No header row')),
                for (var index = 0; index < rows.length && index < 10; index++)
                  DropdownMenuItem(value: index, child: Text('Row ${index + 1}')),
              ],
              onChanged: (value) => setState(() {
                headerRow = value!;
                columns.clear();
                error = null;
              }),
            )),
          ]),
          const SizedBox(height: 16),
          Expanded(child: SingleChildScrollView(scrollDirection: Axis.horizontal,
            child: SingleChildScrollView(child: DataTable(
              columnSpacing: 24,
              columns: [
                const DataColumn(label: Text('Row')),
                for (var index = 0; index < columnCount; index++)
                  DataColumn(label: Text(_columnLetter(index))),
              ],
              rows: [for (var row = 0; row < visible; row++) DataRow(cells: [
                DataCell(Text('${row + 1}')),
                for (var col = 0; col < columnCount; col++)
                  DataCell(ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 210),
                    child: Text(col < rows[row].length ? rows[row][col] : '',
                      overflow: TextOverflow.ellipsis),
                  )),
              ])],
            )),
          )),
          const Divider(),
          Wrap(spacing: 12, runSpacing: 12, children: [
            for (final field in _fields.entries)
              SizedBox(width: 300, child: DropdownButtonFormField<int>(
                key: ValueKey('$sheet:$headerRow:${field.key}'),
                initialValue: columns[field.key],
                isExpanded: true,
                decoration: InputDecoration(labelText:
                    '${field.value}${_requiredFields.contains(field.key) ? ' *' : ''}'),
                items: [
                  const DropdownMenuItem<int>(child: Text('Not mapped')),
                  for (var index = 0; index < columnCount; index++)
                    DropdownMenuItem(value: index,
                      child: Text(_optionLabel(index), overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (value) => setState(() {
                  columns[field.key] = value;
                  error = null;
                }),
              )),
          ]),
          if (error != null) Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        ],
      )),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: columnCount == 0 ? null : _send,
          child: const Text('Send file and mapping')),
      ],
    );
  }
}
