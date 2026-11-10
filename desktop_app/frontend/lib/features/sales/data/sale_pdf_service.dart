import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:mediwise_pc/core/services/local_database_service.dart';

Future<Uint8List> buildSalePdf(Map<String, dynamic> sale) async {
  final document = pw.Document();
  final items = (sale['items'] as List).cast<Map<String, dynamic>>();
  final snapshot = sale['pharmacy_snapshot'];
  final settings = snapshot is String ? Map<String, dynamic>.from(jsonDecode(snapshot) as Map)
      : snapshot is Map ? Map<String, dynamic>.from(snapshot) : <String, dynamic>{};
  final showBatch = settings['show_batch'] != false;
  final showExpiry = settings['show_expiry'] != false;
  final showMrp = settings['show_mrp'] != false;
  final hasDiscount = items.any((item) => item['discount_amount'] != null && item['discount_amount'] != '0.00');
  final hasScheme = items.any((item) => (item['scheme_buy'] as int? ?? 0) > 0);
  final number = sale['bill_no']?.toString().trim();
  final billNumber = number == null || number.isEmpty ? sale['id'].toString() : number;
  String value(dynamic input) => input == null || input.toString().isEmpty ? '-' : input.toString();

  document.addPage(pw.MultiPage(
    pageFormat: settings['layout'] == 'landscape' ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(30),
    maxPages: items.length + 20,
    header: (context) => pw.Padding(padding: const pw.EdgeInsets.only(bottom: 8),
      child: pw.Text(settings['name']?.toString() ?? 'MediWise',
        style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold))),
    footer: (context) => pw.Column(mainAxisSize: pw.MainAxisSize.min,
      crossAxisAlignment: pw.CrossAxisAlignment.stretch, children: [
        if (settings['footer']?.toString().isNotEmpty == true)
          pw.Text(settings['footer'].toString(), style: const pw.TextStyle(fontSize: 9)),
        pw.Align(alignment: pw.Alignment.centerRight,
          child: pw.Text('Page ${context.pageNumber} of ${context.pagesCount}', style: const pw.TextStyle(fontSize: 9))),
      ]),
    build: (context) => [
      for (final key in ['address', 'phone', 'email', 'registration'])
        if (settings[key]?.toString().isNotEmpty == true)
          pw.Text(settings[key].toString(), style: const pw.TextStyle(fontSize: 10)),
      pw.SizedBox(height: 12),
      pw.Text(settings['invoice_title']?.toString() ?? 'Sale Bill',
        style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
      pw.SizedBox(height: 16),
      pw.Text('Bill: $billNumber'),
      pw.Text('Date: ${value(sale['sale_date'])}'),
      pw.Text('Customer: ${value(sale['customer_name'])}'),
      pw.SizedBox(height: 18),
      pw.TableHelper.fromTextArray(
        headers: ['Medicine', if (showBatch) 'Batch', if (showExpiry) 'Expiry',
          'Paid qty', if (hasScheme) 'Scheme / free', if (showMrp) 'MRP', 'Rate', if (hasDiscount) 'Discount', 'Amount'],
        data: items.map((item) => [
          value(item['medicine_name']), if (showBatch) value(item['batch_no']),
          if (showExpiry) value(item['expiry_date']), '${value(item['quantity'])} ${item['base_unit'] ?? 'unit'}',
          if (hasScheme) (item['scheme_buy'] as int? ?? 0) > 0
              ? '${item['scheme_buy']}+${item['scheme_free']}\nFree ${item['free_quantity'] ?? 0}' : '-',
          if (showMrp) value(item['mrp']), value(item['rate']),
          if (hasDiscount) value(item['discount_amount'] ?? '0.00'), value(item['total']),
        ]).toList(),
        columnWidths: {0: const pw.FlexColumnWidth(3)},
        cellStyle: const pw.TextStyle(fontSize: 8),
        headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.grey200),
        cellPadding: const pw.EdgeInsets.all(5),
      ),
      pw.SizedBox(height: 14),
      pw.Align(alignment: pw.Alignment.centerRight, child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          pw.Text('Subtotal: Rs ${value(sale['gross_amount'] ?? sale['total_amount'])}'),
          pw.Text('Item discounts: Rs ${value(sale['item_discount_amount'] ?? '0.00')}'),
          pw.Text('Bill discount: Rs ${value(sale['discount_amount'] ?? '0.00')}'),
        ])),
      pw.SizedBox(height: 8),
      pw.Align(alignment: pw.Alignment.centerRight,
        child: pw.Text('Total: Rs ${value(sale['total_amount'])}',
          style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold))),
    ],
  ));
  return document.save();
}

Future<String?> saveSalePdf(String saleId) async {
  final sale = await LocalDatabase.instance.billDetails(purchase: false, id: saleId);
  final number = sale['bill_no']?.toString().trim();
  final reference = number == null || number.isEmpty ? saleId : number;
  final safeName = reference.replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_');
  final location = await getSaveLocation(
    suggestedName: 'Sale_$safeName.pdf',
    acceptedTypeGroups: [const XTypeGroup(label: 'PDF', extensions: ['pdf'])],
  );
  if (location == null) return null;
  final bytes = await compute(buildSalePdf, sale);
  await XFile.fromData(bytes, mimeType: 'application/pdf', name: 'sale.pdf').saveTo(location.path);
  return location.path;
}
