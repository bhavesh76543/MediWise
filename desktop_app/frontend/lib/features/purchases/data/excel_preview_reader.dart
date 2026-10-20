import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:excel_community/excel_community.dart';
import 'package:xml/xml.dart';

const _spreadsheetNamespace =
    'http://schemas.openxmlformats.org/spreadsheetml/2006/main';

XmlNode _copySpreadsheetXml(XmlNode node) {
  if (node is! XmlElement) return node.copy();
  return XmlElement(
    node.name.namespaceUri == _spreadsheetNamespace
        ? XmlName.parts(node.name.local, namespaceUri: _spreadsheetNamespace)
        : node.name,
    node.attributes.map((attribute) => attribute.copy()),
    node.children.map(_copySpreadsheetXml),
    node.isSelfClosing,
  );
}

List<int> _prepareXlsx(List<int> bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  const relationsPath = 'xl/_rels/workbook.xml.rels';
  final relations = archive.findFile(relationsPath);
  var changed = false;
  final document = relations == null
      ? null : XmlDocument.parse(utf8.decode(relations.content));
  for (final relation in document?.findAllElements('Relationship') ?? <XmlElement>[]) {
    final type = relation.getAttribute('Type') ?? '';
    final target = relation.getAttribute('Target') ?? '';
    // The reader adds "xl/" itself when locating the styles file.
    if (type.endsWith('/styles') && target.startsWith('/xl/')) {
      relation.setAttribute('Target', target.substring(4));
      changed = true;
    }
  }
  if (changed) {
    archive.addFile(ArchiveFile.string(relationsPath, document!.toXmlString()));
  }

  // Some exporters prefix SpreadsheetML tags; this reader expects bare names.
  for (final file in archive.files.toList()) {
    if (!file.name.startsWith('xl/') || !file.name.endsWith('.xml')) continue;
    final xml = XmlDocument.parse(utf8.decode(file.content));
    final prefixed = xml.descendants.whereType<XmlElement>().any((element) =>
        element.name.namespaceUri == _spreadsheetNamespace &&
        element.name.prefix != null);
    final plainStrings = xml.descendants.whereType<XmlElement>().any((element) =>
        element.name.local == 'c' && element.getAttribute('t') == 'str' &&
        !element.childElements.any((child) => child.name.local == 'f'));
    if (!prefixed && !plainStrings) continue;
    final normalized = XmlDocument(xml.children.map(_copySpreadsheetXml));
    normalized.rootElement.setAttribute('xmlns', _spreadsheetNamespace);
    for (final cell in normalized.findAllElements('c')) {
      if (cell.getAttribute('t') != 'str' || cell.findElements('f').isNotEmpty) continue;
      final value = cell.getElement('v');
      if (value == null) continue;
      cell.setAttribute('t', 'inlineStr');
      cell.children.remove(value);
      cell.children.add(XmlElement(const XmlName.parts('is'), [], [
        XmlElement(const XmlName.parts('t'), [], [XmlText(value.innerText)]),
      ]));
    }
    archive.addFile(ArchiveFile.string(file.name, normalized.toXmlString()));
    changed = true;
  }
  if (!changed) return bytes;
  return ZipEncoder().encodeBytes(archive);
}

Excel _openWorkbook(String path) {
  final bytes = File(path).readAsBytesSync();
  return Excel.decodeBytes(
      path.toLowerCase().endsWith('.xlsx') ? _prepareXlsx(bytes) : bytes);
}

Map<String, List<List<String>>> readExcelPreview(String path) {
  final workbook = _openWorkbook(path);
  return {
    for (final entry in workbook.tables.entries)
      entry.key: entry.value.rows.take(20).map((row) =>
          row.map((cell) => cell?.displayText.trim() ?? '').toList()).toList(),
  };
}

String normalizeImportDate(String text) {
  if (text.isEmpty) return '';
  final iso = RegExp(r'^\d{4}-\d{2}-\d{2}(?:T.*)?$');
  if (iso.hasMatch(text)) return text.substring(0, 10);
  final serial = double.tryParse(text);
  if (serial != null && serial >= 20000 && serial < 100000) {
    return DateTime.utc(1899, 12, 30).add(Duration(days: serial.floor()))
        .toIso8601String().substring(0, 10);
  }
  final parts = RegExp(r'^(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4})$').firstMatch(text);
  if (parts != null) {
    return '${parts[3]}-${parts[2]!.padLeft(2, '0')}-${parts[1]!.padLeft(2, '0')}';
  }
  return text;
}

List<Map<String, String>> readMappedExcelRows(Map<String, dynamic> input) {
  final workbook = _openWorkbook(input['path'] as String);
  final mapping = input['mapping'] as Map<String, dynamic>;
  final sheet = workbook.tables[mapping['sheet']];
  if (sheet == null) throw const FormatException('Selected sheet was not found');
  final columns = Map<String, dynamic>.from(mapping['columns'] as Map);
  final result = <Map<String, String>>[];
  final rows = sheet.rows;
  for (var index = mapping['data_start_row'] as int; index < rows.length; index++) {
    final row = rows[index];
    final item = <String, String>{};
    for (final field in ['medicine_name', 'batch_no', 'expiry_date', 'quantity', 'rate', 'mrp']) {
      final column = columns[field] as int?;
      var text = column != null && column < row.length
          ? row[column]?.displayText.trim() ?? '' : '';
      if (field == 'expiry_date') text = normalizeImportDate(text);
      if (['quantity', 'rate', 'mrp'].contains(field)) {
        text = text.replaceAll(',', '').replaceAll(RegExp(r'^(?:Rs\.?|INR|\u20b9)\s*', caseSensitive: false), '');
        if (field == 'quantity') text = text.replaceFirst(RegExp(r'\.0+$'), '');
      }
      item[field] = text;
    }
    if (item.values.every((value) => value.isEmpty)) continue;
    item['source_row'] = '${index + 1}';
    result.add(item);
  }
  return result;
}
