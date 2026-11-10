import 'dart:async';
import 'dart:convert';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import 'package:mediwise_pc/core/services/api_service.dart';
import 'package:mediwise_pc/core/services/local_database_service.dart';
import 'package:mediwise_pc/features/medicines/models/medicine.dart';
import 'package:mediwise_pc/features/purchases/screens/excel_mapping_screen.dart';
import 'package:mediwise_pc/features/purchases/data/excel_preview_reader.dart';
import 'package:mediwise_pc/features/purchases/screens/purchase_import_review_screen.dart';
import 'package:mediwise_pc/features/billing/widgets/bill_editor.dart';
import 'package:mediwise_pc/features/sales/screens/sale_entry_screen.dart';
import 'package:mediwise_pc/features/sales/widgets/sale_pdf_button.dart';
import 'package:mediwise_pc/features/sales/widgets/held_sales_dialog.dart';
import 'package:mediwise_pc/features/sales/widgets/pharmacy_settings_dialog.dart';

class BillingPage extends StatefulWidget {
  const BillingPage({super.key, required this.purchase});
  final bool purchase;

  @override
  State<BillingPage> createState() => _BillingPageState();
}

class _BillingPageState extends State<BillingPage> {
  final api = LocalApi();
  List<Medicine> medicines = [];
  List<Map<String, dynamic>> bills = [];
  bool loading = true;
  bool importing = false;
  bool openingSale = false;
  String? error;
  final search = TextEditingController();
  DateTimeRange? dateRange;
  Timer? searchTimer;
  int loadRequest = 0;

  String get path => widget.purchase ? '/purchases' : '/sales';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() { searchTimer?.cancel(); search.dispose(); super.dispose(); }

  String _date(DateTime date) => date.toIso8601String().substring(0, 10);

  Future<void> _chooseDates() async {
    final selected = await showDateRangePicker(context: context, firstDate: DateTime(2000),
      lastDate: DateTime(2100), initialDateRange: dateRange);
    if (selected == null || !mounted) return;
    setState(() => dateRange = selected);
    await _load();
  }

  Future<void> _heldBills() async {
    final id = await showDialog<String>(context: context, builder: (_) => const HeldSalesDialog());
    if (id != null && mounted) await _newBill(null, id);
  }

  Future<void> _pharmacySettings() async {
    try {
      final settings = await LocalDatabase.instance.pharmacySettings();
      if (!mounted) return;
      await showDialog<bool>(context: context, builder: (_) => PharmacySettingsDialog(initial: settings));
    } catch (exception) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exception')));
    }
  }

  @override
  void didUpdateWidget(covariant BillingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.purchase != widget.purchase) _load();
  }

  Future<void> _load() async {
    final request = ++loadRequest;
    setState(() { loading = true; error = null; });
    try {
      final stock = widget.purchase ? await LocalDatabase.instance.medicines() : <Medicine>[];
      final history = await LocalDatabase.instance.bills(purchase: widget.purchase,
        search: search.text, fromDate: dateRange == null ? null : _date(dateRange!.start),
        toDate: dateRange == null ? null : _date(dateRange!.end));
      if (mounted && request == loadRequest) setState(() { medicines = stock; bills = history; });
    } catch (exception) {
      if (mounted && request == loadRequest) setState(() => error = '$exception');
    } finally {
      if (mounted && request == loadRequest) setState(() => loading = false);
    }
  }

  Future<void> _newBill([Map<String, dynamic>? previousSale, String? draftId]) async {
    if (!widget.purchase) {
      if (openingSale) return;
      setState(() => openingSale = true);
      try {
        final stock = await LocalDatabase.instance.medicines();
        final held = draftId == null ? null : await LocalDatabase.instance.heldSale(draftId);
        if (!mounted) return;
        final saved = await Navigator.push<String>(context, MaterialPageRoute(
          builder: (_) => SaleEntryScreen(medicines: stock, initialSale: previousSale, initialDraft: held),
        ));
        if (saved != null && mounted) {
          await _load();
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(saved == 'held' ? 'Bill held; stock unchanged' : 'Sale saved; stock reduced')),
          );
        }
      } catch (exception) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$exception')),
          );
        }
      } finally {
        if (mounted) setState(() => openingSale = false);
      }
      return;
    }
    final draft = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => BillEditor(purchase: widget.purchase, medicines: medicines),
    );
    if (draft == null) return;
    try {
      await api.request('POST', path, draft);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(widget.purchase ? 'Purchase saved; stock increased' : 'Sale saved')),
        );
      }
    } catch (exception) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exception')));
    }
  }

  Future<void> _importExcel() async {
    if (importing) return;
    setState(() => importing = true);
    try {
      const excelFiles = XTypeGroup(label: 'Excel files', extensions: ['xlsx', 'xls']);
      final file = await openFile(acceptedTypeGroups: [excelFiles]);
      if (file == null || !mounted) return;
      final mapping = await showExcelMapping(context, file.path);
      if (mapping == null || !mounted) return;
      final saved = await Navigator.push<bool>(context, MaterialPageRoute(
        builder: (_) => PurchaseImportReviewScreen(filename: file.name,
          loadRows: () => compute(readMappedExcelRows, {'path': file.path, 'mapping': mapping}),
          supplier: Map<String, dynamic>.from(mapping['supplier'] as Map),
          mapping: {for (final key in ['sheet', 'header_row', 'data_start_row', 'columns', 'headers']) key: mapping[key]}),
      ));
      if (saved == true && mounted) {
        await _load();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('Purchase imported; stock increased'),
        ));
      }
    } catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exception')));
      }
    } finally {
      if (mounted) setState(() => importing = false);
    }
  }

  Future<void> _showBill(Map<String, dynamic> bill) async {
    try {
      final detail = await LocalDatabase.instance.billDetails(
        purchase: widget.purchase, id: bill['id'] as String);
      if (!mounted) return;
      final resell = await showDialog<bool>(context: context, builder: (context) {
        final items = (detail['items'] as List<dynamic>).cast<Map<String, dynamic>>();
        final supplierDetails = widget.purchase
            ? Map<String, dynamic>.from(jsonDecode(detail['supplier_snapshot'] as String? ?? '{}') as Map)
            : <String, dynamic>{};
        return AlertDialog(
          title: Text('${widget.purchase ? 'Purchase' : 'Sale'} ${detail['bill_no'] ?? ''}'),
          content: SizedBox(width: 700, child: SingleChildScrollView(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${widget.purchase ? 'Supplier' : 'Customer'}: ${detail[widget.purchase ? 'supplier_name' : 'customer_name'] ?? '-'}'),
              for (final field in ['phone', 'address', 'registration'])
                if (supplierDetails[field]?.toString().isNotEmpty == true) Text(supplierDetails[field].toString()),
              const SizedBox(height: 12),
              ...items.map((item) => ListTile(
                dense: true,
                title: Text('${item['medicine_name']}  |  ${item['batch_no'] ?? '-'}'),
                subtitle: Text('${item['quantity']} ${item['base_unit'] ?? 'unit'}  x  Rs ${item['rate']}${!widget.purchase ? ' | Discount Rs ${item['discount_amount'] ?? '0.00'}' : ''}'
                  '${!widget.purchase && (item['scheme_buy'] as int? ?? 0) > 0 ? ' | Scheme ${item['scheme_buy']}+${item['scheme_free']} | Free ${item['free_quantity']}' : ''}'),
                trailing: Text('Rs ${item['total']}'),
              )),
              const Divider(),
              if (!widget.purchase) Text('Subtotal Rs ${detail['gross_amount']} | Item discounts Rs ${detail['item_discount_amount']} | Bill discount Rs ${detail['discount_amount']}'),
              Align(alignment: Alignment.centerRight, child: Text('Total: Rs ${detail['total_amount']}',
                  style: Theme.of(context).textTheme.titleMedium)),
            ],
          ))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
            if (!widget.purchase) SalePdfButton(saleId: detail['id'] as String),
            if (!widget.purchase) FilledButton.icon(
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.replay), label: const Text('Resell')),
          ],
        );
      });
      if (resell == true && mounted) await _newBill(detail);
    } catch (exception) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$exception')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.purchase ? 'Purchases' : 'Sales';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(28, 28, 28, 18),
        child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16, runSpacing: 12, children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('${bills.length} saved ${widget.purchase ? 'purchases' : 'sales'}',
                style: const TextStyle(fontSize: 13, color: Color(0xFF687580))),
            ]),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (!widget.purchase) ...[
                OutlinedButton.icon(onPressed: openingSale ? null : _heldBills,
                  icon: const Icon(Icons.pause_circle_outline), label: const Text('Held bills')),
                IconButton(onPressed: _pharmacySettings, tooltip: 'Pharmacy and invoice settings', icon: const Icon(Icons.store_outlined)),
              ],
              if (widget.purchase)
                OutlinedButton.icon(
                  onPressed: importing ? null : _importExcel,
                  icon: const Icon(Icons.upload_file_outlined),
                  label: Text(importing ? 'Importing...' : 'Import Excel'),
                ),
              FilledButton.icon(onPressed: openingSale ? null : _newBill, icon: const Icon(Icons.add),
                label: Text(openingSale ? 'Loading...' : widget.purchase ? 'New purchase' : 'New sale')),
            ]),
          ]),
      ),
      if (!widget.purchase) Padding(padding: const EdgeInsets.fromLTRB(28, 0, 28, 16),
        child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(width: 330, child: TextField(controller: search,
            decoration: InputDecoration(hintText: 'Bill number or customer', prefixIcon: const Icon(Icons.search),
              border: const OutlineInputBorder(), isDense: true,
              suffixIcon: search.text.isEmpty ? null : IconButton(tooltip: 'Clear search', icon: const Icon(Icons.close),
                onPressed: () { searchTimer?.cancel(); search.clear(); _load(); })),
            onChanged: (_) {
              setState(() {});
              searchTimer?.cancel(); searchTimer = Timer(const Duration(milliseconds: 180), _load);
            })),
          OutlinedButton.icon(onPressed: _chooseDates, icon: const Icon(Icons.date_range_outlined),
            label: Text(dateRange == null ? 'Date range' : '${_date(dateRange!.start)} to ${_date(dateRange!.end)}')),
          if (dateRange != null) IconButton(tooltip: 'Clear date filter', icon: const Icon(Icons.close),
            onPressed: () { setState(() => dateRange = null); _load(); }),
          IconButton(tooltip: 'Refresh bills', onPressed: _load, icon: const Icon(Icons.refresh)),
        ])),
      if (loading) const LinearProgressIndicator(minHeight: 2),
      if (error != null) Padding(padding: const EdgeInsets.all(28), child: Text(error!)),
      if (!loading && error == null) Expanded(child: bills.isEmpty
        ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(widget.purchase ? Icons.receipt_long_outlined : Icons.point_of_sale_outlined,
              size: 40, color: const Color(0xFF8B9DA4)),
            const SizedBox(height: 14),
            Text('No ${title.toLowerCase()} yet', style: Theme.of(context).textTheme.titleMedium),
          ]))
        : ListView.separated(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
            itemCount: bills.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final bill = bills[index];
              return ListTile(
                leading: Container(width: 38, height: 38,
                  decoration: BoxDecoration(color: widget.purchase ? const Color(0xFFEEF1F8) : const Color(0xFFE7F3EE),
                    borderRadius: BorderRadius.circular(6)),
                  child: Icon(widget.purchase ? Icons.receipt_long_outlined : Icons.receipt_outlined,
                    size: 19, color: widget.purchase ? const Color(0xFF526DA3) : const Color(0xFF087F72))),
                title: Text(bill['bill_no']?.toString().isNotEmpty == true
                    ? bill['bill_no'].toString() : 'Bill ${bill['id'].toString().substring(0, 8)}'),
                subtitle: Text('${bill[widget.purchase ? 'supplier_name' : 'customer_name'] ?? '-'}  |  ${bill[widget.purchase ? 'purchase_date' : 'sale_date']}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('Rs ${bill['total_amount']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(width: 20),
                  const Icon(Icons.chevron_right, size: 18, color: Color(0xFF87959F)),
                ]),
                onTap: () => _showBill(bill),
              );
            },
          )),
    ]);
  }
}
