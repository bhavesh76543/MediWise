import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:mediwise_pc/features/purchases/data/excel_preview_reader.dart';
import 'package:mediwise_pc/features/purchases/data/supplier_mapping.dart';
import 'package:mediwise_pc/features/purchases/widgets/supplier_fields.dart';
import 'package:mediwise_pc/core/services/local_database_service.dart';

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

Future<Map<String, dynamic>?> showExcelMapping(
    BuildContext context, String path) async {
  final size = await File(path).length();
  if (size == 0 || size > 20 * 1024 * 1024) {
    throw Exception('Choose a non-empty Excel file up to 20 MB');
  }
  final sheets = await compute(readExcelPreview, path);
  if (!context.mounted) return null;
  if (sheets.isEmpty || sheets.values.every((rows) => rows.isEmpty)) {
    throw Exception('No rows found in this workbook');
  }
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (_) => ExcelMappingDialog(sheets: sheets),
  );
}

class ExcelMappingDialog extends StatefulWidget {
  const ExcelMappingDialog({super.key, required this.sheets});
  final Map<String, List<List<String>>> sheets;

  @override
  State<ExcelMappingDialog> createState() => _ExcelMappingDialogState();
}

class _ExcelMappingDialogState extends State<ExcelMappingDialog> {
  final form = GlobalKey<FormState>();
  final supplier = SupplierDraft();
  Map<String, dynamic>? previousMapping;
  bool loadingMapping = false;
  int supplierRequest = 0;
  int mappingRevision = 0;
  String? mappingNotice;
  late String sheet = widget.sheets.entries.firstWhere(
      (entry) => entry.value.isNotEmpty).key;
  int headerRow = 0;
  final columns = <String, int?>{};
  String? error;

  @override
  void dispose() { supplier.dispose(); super.dispose(); }

  Future<void> _supplierSelected(Map<String, dynamic>? selected) async {
    final request = ++supplierRequest;
    setState(() { previousMapping = null; loadingMapping = selected != null; mappingNotice = null;
      columns.clear(); mappingRevision++; error = null; });
    if (selected == null) return;
    try {
      final mapping = await LocalDatabase.instance.supplierMapping(selected['id'] as String);
      if (mounted && request == supplierRequest) {
        setState(() {
          previousMapping = mapping;
          mappingNotice = mapping == null ? 'No saved mapping for this supplier' : 'Previous mapping available';
        });
      }
    } catch (exception) {
      if (mounted && request == supplierRequest) setState(() => error = '$exception');
    } finally {
      if (mounted && request == supplierRequest) setState(() => loadingMapping = false);
    }
  }

  void _usePreviousMapping() {
    try {
      final mapping = reuseSupplierMapping(previousMapping!, widget.sheets, sheet);
      setState(() {
        sheet = mapping['sheet'] as String;
        headerRow = mapping['header_row'] as int;
        columns.clear();
        for (final entry in (mapping['columns'] as Map).entries) {
          columns[entry.key as String] = entry.value as int;
        }
        mappingRevision++;
        error = null;
        mappingNotice = 'Previous mapping loaded';
      });
    } on FormatException catch (exception) {
      setState(() { columns.clear(); mappingRevision++; mappingNotice = 'Manual mapping required'; error = exception.message; });
    }
  }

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
    if (!form.currentState!.validate()) {
      setState(() => error = 'Enter the supplier name above');
      return;
    }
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
      'headers': headerRow < 0 ? <String>[] : List.generate(columnCount,
          (index) => index < rows[headerRow].length ? rows[headerRow][index] : ''),
      'supplier': supplier.payload,
    });
  }

  @override
  Widget build(BuildContext context) {
    final previewStart = headerRow > 0 ? headerRow - 1 : 0;
    final previewEnd = rows.length < previewStart + 10 ? rows.length : previewStart + 10;
    return AlertDialog(
      title: const Text('Map purchase columns'),
      content: SizedBox(width: 980, height: MediaQuery.sizeOf(context).height * .7,
        child: Form(key: form, child: SingleChildScrollView(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SupplierFields(controller: supplier, requiredName: true, onSelected: _supplierSelected),
          if (loadingMapping) const LinearProgressIndicator(),
          if (mappingNotice != null || previousMapping != null) Wrap(spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (mappingNotice != null) Text(mappingNotice!),
              if (previousMapping != null) OutlinedButton.icon(onPressed: _usePreviousMapping,
                icon: const Icon(Icons.restore), label: const Text('Use previous mapping')),
            ]),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: DropdownButtonFormField<String>(
              key: ValueKey(sheet),
              initialValue: sheet,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Sheet'),
              items: widget.sheets.entries.where((entry) => entry.value.isNotEmpty)
                  .map((entry) => DropdownMenuItem(
                value: entry.key,
                child: Text(entry.key, overflow: TextOverflow.ellipsis))).toList(),
              onChanged: (value) => setState(() {
                sheet = value!;
                headerRow = 0;
                columns.clear();
                mappingRevision++;
                mappingNotice = null;
                error = null;
              }),
            )),
            const SizedBox(width: 16),
            SizedBox(width: 190, child: DropdownButtonFormField<int>(
              key: ValueKey('$sheet:$headerRow'),
              initialValue: headerRow,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Column names on'),
              items: [
                const DropdownMenuItem(value: -1, child: Text('No header row')),
                for (var index = 0; index < rows.length && index < 20; index++)
                  DropdownMenuItem(value: index, child: Text('Row ${index + 1}')),
              ],
              onChanged: (value) => setState(() {
                headerRow = value!;
                columns.clear();
                mappingRevision++;
                mappingNotice = null;
                error = null;
              }),
            )),
          ]),
          const SizedBox(height: 16),
          SizedBox(height: 220, child: SingleChildScrollView(scrollDirection: Axis.horizontal,
            child: SingleChildScrollView(child: DataTable(
              columnSpacing: 24,
              columns: [
                const DataColumn(label: Text('Row')),
                for (var index = 0; index < columnCount; index++)
                  DataColumn(label: Text(_columnLetter(index))),
              ],
              rows: [for (var row = previewStart; row < previewEnd; row++) DataRow(cells: [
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
                key: ValueKey('$sheet:$headerRow:${field.key}:$mappingRevision'),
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
        ],
      )))),
      actions: [
        if (error != null) SizedBox(width: 500, child: Text(error!,
          style: TextStyle(color: Theme.of(context).colorScheme.error))),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: columnCount == 0 || loadingMapping ? null : _send,
          child: const Text('Review rows')),
      ],
    );
  }
}
