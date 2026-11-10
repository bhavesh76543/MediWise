import 'package:flutter/material.dart';

import 'package:mediwise_pc/core/services/api_service.dart';
import 'package:mediwise_pc/core/services/local_database_service.dart';
import 'package:mediwise_pc/features/billing/widgets/bill_line_editor.dart';
import 'package:mediwise_pc/features/medicines/models/medicine.dart';
import 'package:mediwise_pc/features/sales/widgets/customer_suggestion_field.dart';
import 'package:mediwise_pc/features/sales/widgets/customer_bills_dialog.dart';
import 'package:mediwise_pc/features/sales/widgets/sale_pdf_button.dart';
import 'package:mediwise_pc/features/sales/data/sale_calculations.dart';
import 'package:mediwise_pc/features/sales/widgets/sale_scheme_dialog.dart';

class SaleEntryScreen extends StatefulWidget {
  const SaleEntryScreen({super.key, required this.medicines, this.initialSale, this.initialDraft});
  final List<Medicine> medicines;
  final Map<String, dynamic>? initialSale;
  final Map<String, dynamic>? initialDraft;

  @override
  State<SaleEntryScreen> createState() => _SaleEntryScreenState();
}

class _SaleEntryScreenState extends State<SaleEntryScreen> {
  final customer = TextEditingController();
  final billFocus = FocusNode();
  final addMedicineFocus = FocusNode();
  final bill = TextEditingController();
  final discount = TextEditingController(text: '0.00');
  String discountType = 'amount';
  late final requestId = widget.initialDraft?['id'] as String? ?? LocalApi.newRequestId();
  int draftVersion = 0;
  String? draftNotes;
  final items = <Map<String, dynamic>>[];
  bool saving = false;
  bool loadingHistory = false;
  String? sourceSaleId;
  String? error;

  @override
  void initState() {
    super.initState();
    if (widget.initialSale != null) _applyResale(widget.initialSale!);
    if (widget.initialDraft != null) _restoreDraft(widget.initialDraft!);
  }

  void _restoreDraft(Map<String, dynamic> held) {
    final draft = Map<String, dynamic>.from(held['draft'] as Map);
    draftVersion = held['version'] as int;
    customer.text = draft['customer_name']?.toString() ?? '';
    bill.text = draft['bill_no']?.toString() ?? '';
    discountType = draft['discount_type']?.toString() ?? 'amount';
    discount.text = draft['discount_value']?.toString() ?? '0.00';
    draftNotes = draft['notes']?.toString();
    for (final value in draft['items'] as List) {
      final item = Map<String, dynamic>.from(value as Map);
      final matches = widget.medicines.where((medicine) => medicine.id == item['medicine_id']);
      item['_base_unit'] = matches.isEmpty ? 'unit' : matches.first.baseUnit;
      item['_needs_review'] = item['requires_review'] == true || (item['medicine_id'] != null && matches.isEmpty);
      items.add(item);
    }
    error = _stockError(items);
  }

  Map<String, dynamic> _payload() => {
    'customer_name': customer.text.trim().isEmpty ? null : customer.text.trim(),
    'bill_no': bill.text.trim().isEmpty ? null : bill.text.trim(),
    'discount_type': discountType, 'discount_value': discount.text.trim(),
    'notes': sourceSaleId != null ? 'Resale from sale $sourceSaleId' : draftNotes,
    'items': items.map((item) => {...item, 'requires_review': item['_needs_review'] == true}).toList(),
  };

  Future<void> _hold() async {
    if (saving || items.isEmpty) return;
    try { calculateSale(items, discountType, discount.text); }
    on FormatException catch (exception) { setState(() => error = exception.message); return; }
    setState(() { saving = true; error = null; });
    try {
      await LocalApi().request('PUT', '/sales/drafts/$requestId', {..._payload(), 'version': draftVersion});
      if (mounted) {
        setState(() => saving = false);
        Navigator.pop(context, 'held');
      }
    } catch (exception) {
      if (mounted) setState(() { saving = false; error = '$exception'; });
    }
  }

  void _applyResale(Map<String, dynamic> sale) {
    final draft = <Map<String, dynamic>>[];
    for (final value in sale['items'] as List<dynamic>) {
      final old = Map<String, dynamic>.from(value as Map);
      Medicine? current;
      for (final medicine in widget.medicines) {
        if (medicine.id == old['medicine_id']) { current = medicine; break; }
      }
      if (current == null) {
        for (final medicine in widget.medicines) {
          if (medicine.name.trim().toLowerCase() == old['medicine_name'].toString().trim().toLowerCase() &&
              medicine.batch == (old['batch_no'] ?? '')) { current = medicine; break; }
        }
      }
      draft.add({
        'medicine_id': current?.id,
        'medicine_name': current?.name ?? old['medicine_name'],
        'batch_no': current?.batch ?? old['batch_no'],
        'expiry_date': current?.expiry.isNotEmpty == true ? current!.expiry : current != null ? null : old['expiry_date'],
        'quantity': old['quantity'],
        'rate': current?.mrp ?? old['rate'],
        'mrp': current?.mrp ?? old['mrp'],
        'discount_type': old['discount_type'] ?? 'amount',
        'discount_value': old['discount_value'] ?? '0.00',
        'scheme_buy': old['scheme_buy'] ?? 0,
        'scheme_free': old['scheme_free'] ?? 0,
        '_base_unit': current?.baseUnit ?? 'unit',
        if (current == null) '_needs_review': true,
      });
    }
    customer.text = sale['customer_name']?.toString() ?? '';
    bill.clear();
    sourceSaleId = sale['id']?.toString();
    discountType = sale['discount_type']?.toString() ?? 'amount';
    discount.text = sale['discount_value']?.toString() ?? '0.00';
    items.clear();
    items.addAll(draft);
    error = _stockError(items);
  }

  Future<void> _previousBill() async {
    if (loadingHistory || customer.text.trim().isEmpty) return;
    setState(() { loadingHistory = true; error = null; });
    try {
      final name = customer.text.trim();
      final history = await LocalDatabase.instance.bills(purchase: false, customerName: name);
      if (!mounted) return;
      if (history.isEmpty) {
        setState(() => error = 'No previous bills for $name');
        return;
      }
      final detail = await showDialog<Map<String, dynamic>>(context: context,
        builder: (_) => CustomerBillsDialog(customerName: name, bills: history,
          loadBill: (id) => LocalDatabase.instance.billDetails(purchase: false, id: id)),
      );
      if (detail == null || !mounted) return;
      if (items.isNotEmpty) {
        final replace = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
          title: const Text('Replace current cart?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Replace cart')),
          ],
        ));
        if (replace != true || !mounted) return;
      }
      if (mounted) setState(() => _applyResale(detail));
    } catch (exception) {
      if (mounted) setState(() => error = '$exception');
    } finally {
      if (mounted) setState(() => loadingHistory = false);
    }
  }

  @override
  void dispose() {
    billFocus.dispose();
    addMedicineFocus.dispose();
    customer.dispose();
    bill.dispose();
    discount.dispose();
    super.dispose();
  }

  String? _stockError(List<Map<String, dynamic>> draft) {
    final totals = <String, int>{};
    for (final item in draft) {
      if (item['_needs_review'] == true) {
        return '${item['medicine_name']}: stock batch not found; edit this item before saving';
      }
      final id = item['medicine_id'] as String?;
      try {
        final quantity = stockQuantity(item);
        if (id != null) totals[id] = (totals[id] ?? 0) + quantity;
      } on FormatException catch (exception) { return exception.message; }
    }
    for (final medicine in widget.medicines) {
      if ((totals[medicine.id] ?? 0) > medicine.quantity) {
        return '${medicine.name} (${medicine.batch}): only ${medicine.quantity} available';
      }
    }
    return null;
  }

  Future<void> _editItem([int? index]) async {
    final item = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => BillLineEditor(purchase: false, medicines: widget.medicines,
        initialItem: index == null ? null : items[index]),
    );
    if (item == null || !mounted) return;
    item['_base_unit'] = 'unit';
    for (final medicine in widget.medicines) {
      if (medicine.id == item['medicine_id'] || medicine.key == item['medicine_name'].toString().trim().toLowerCase()) {
        item['_base_unit'] = medicine.baseUnit;
        break;
      }
    }
    final draft = List<Map<String, dynamic>>.from(items);
    if (index == null) {
      draft.add(item);
    } else {
      draft[index] = item;
    }
    final issue = _stockError(draft);
    setState(() {
      error = issue;
      if (issue == null) { items.clear(); items.addAll(draft); }
    });
  }

  Future<void> _scheme(int index) async {
    final scheme = await showDialog<Map<String, dynamic>>(context: context,
      builder: (_) => SaleSchemeDialog(item: items[index]));
    if (scheme == null || !mounted) return;
    final updated = {...items[index], ...scheme};
    final draft = List<Map<String, dynamic>>.from(items)..[index] = updated;
    final issue = _stockError(draft);
    setState(() {
      error = issue;
      if (issue == null) items[index] = updated;
    });
  }

  void _changeQuantity(int index, int change) {
    final item = Map<String, dynamic>.from(items[index]);
    final quantity = (item['quantity'] as int) + change;
    if (quantity < 1 || quantity > 2147483647) return;
    item['quantity'] = quantity;
    final draft = List<Map<String, dynamic>>.from(items)..[index] = item;
    final issue = _stockError(draft);
    setState(() {
      error = issue;
      if (issue == null) items[index] = item;
    });
  }

  String _amount(Map<String, dynamic> item) {
    try { return centsText(lineNet(item)); }
    on FormatException { return '-'; }
  }

  Future<void> _save() async {
    if (saving || items.isEmpty) return;
    final issue = _stockError(items);
    if (issue != null) { setState(() => error = issue); return; }
    try { calculateSale(items, discountType, discount.text); }
    on FormatException catch (exception) { setState(() => error = exception.message); return; }
    setState(() { saving = true; error = null; });
    late final dynamic saved;
    try {
      saved = await LocalApi().request('POST', '/sales', {
        ..._payload(), 'request_id': requestId,
        if (draftVersion > 0) ...{'draft_id': requestId, 'draft_version': draftVersion},
      });
    } catch (exception) {
      if (mounted) setState(() { saving = false; error = '$exception'; });
      return;
    }
    if (!mounted) return;
    try {
      await showDialog<void>(context: context, builder: (context) => AlertDialog(
        title: Text('Sale ${saved['bill_no']} saved'),
        content: const Text('Stock updated successfully.'),
        actions: [
          SalePdfButton(saleId: saved['id'] as String),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
        ],
      ));
    } finally {
      if (mounted) {
        setState(() => saving = false);
        Navigator.pop(context, 'saved');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Map<String, int>? totals;
    String? discountError;
    try { totals = calculateSale(items, discountType, discount.text); }
    on FormatException catch (exception) { discountError = exception.message; }
    final units = items.fold<int>(0, (sum, item) => sum + (item['quantity'] as int));
    final freeUnits = items.fold<int>(0, (sum, item) => sum + freeQuantity(item));
    return PopScope(canPop: !saving, child: Scaffold(
      appBar: AppBar(title: Text(draftVersion > 0 ? 'Resume held sale' : 'New sale')),
      body: AbsorbPointer(absorbing: saving, child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Wrap(spacing: 16, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(width: 300, child: CustomerSuggestionField(controller: customer,
                autofocus: true,
                onSubmitted: () => billFocus.requestFocus(),
                onChanged: () => setState(() {}),
                onError: (message) => setState(() => error = message))),
              OutlinedButton.icon(
                onPressed: customer.text.trim().isEmpty || loadingHistory ? null : _previousBill,
                icon: const Icon(Icons.history),
                label: Text(loadingHistory ? 'Loading...' : 'Previous bill')),
              SizedBox(width: 220, child: TextField(controller: bill,
                focusNode: billFocus,
                textInputAction: TextInputAction.next,
                onSubmitted: (_) => addMedicineFocus.requestFocus(),
                decoration: const InputDecoration(labelText: 'Bill number (optional)', hintText: 'Automatic on save'))),
              FilledButton.icon(focusNode: addMedicineFocus, onPressed: _editItem, icon: const Icon(Icons.add_shopping_cart),
                label: const Text('Add medicine')),
            ]),
          const SizedBox(height: 24),
          Text('Cart (${items.length})', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          Expanded(child: items.isEmpty
            ? const Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.shopping_cart_outlined, size: 42),
                SizedBox(height: 12), Text('No medicines in cart'),
              ]))
            : LayoutBuilder(builder: (context, constraints) =>
              SingleChildScrollView(scrollDirection: Axis.horizontal,
                child: SizedBox(width: constraints.maxWidth < 1300 ? 1300 : constraints.maxWidth,
                  child: Column(children: [
                    const SizedBox(height: 40, child: Row(children: [
                      Expanded(child: Text('Medicine', style: TextStyle(fontWeight: FontWeight.w600))),
                      SizedBox(width: 120, child: Text('Scheme')),
                      SizedBox(width: 130, child: Text('Batch')),
                      SizedBox(width: 120, child: Text('Expiry')),
                      SizedBox(width: 100, child: Text('MRP')),
                      SizedBox(width: 100, child: Text('Sale rate')),
                      SizedBox(width: 160, child: Text('Quantity')),
                      SizedBox(width: 110, child: Text('Amount')),
                      SizedBox(width: 96),
                    ])),
                    const Divider(height: 1),
                    Expanded(child: ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = items[index];
                        return SizedBox(height: 112, child: Row(children: [
                          Expanded(child: Padding(padding: const EdgeInsets.only(right: 12),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(item['medicine_name'] as String, maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                                if (item['_needs_review'] == true) const Text('Needs review')
                                else Text('${item['medicine_id'] == null ? 'Unlisted | ' : ''}Prices / ${item['_base_unit'] ?? 'unit'}'),
                                if (moneyCents(item['discount_value'] ?? '0') > 0)
                                  Text('Discount: ${item['discount_value']}${item['discount_type'] == 'percent' ? '%' : ' Rs'}',
                                    style: const TextStyle(fontSize: 11)),
                                if ((item['scheme_buy'] as int? ?? 0) > 0)
                                  Text('Free ${freeQuantity(item)} | Stock ${stockQuantity(item)} ${item['_base_unit'] ?? 'unit'}',
                                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                              ]))),
                          SizedBox(width: 120, child: Row(children: [
                            IconButton(tooltip: 'Apply or edit scheme', icon: const Icon(Icons.local_offer_outlined),
                              onPressed: () => _scheme(index)),
                            Expanded(child: Text((item['scheme_buy'] as int? ?? 0) > 0
                              ? '${item['scheme_buy']}+${item['scheme_free']}' : '-', overflow: TextOverflow.ellipsis)),
                          ])),
                          SizedBox(width: 130, child: Text(item['batch_no']?.toString() ?? '-',
                            overflow: TextOverflow.ellipsis)),
                          SizedBox(width: 120, child: Text(item['expiry_date']?.toString() ?? '-',
                            overflow: TextOverflow.ellipsis)),
                          SizedBox(width: 100, child: Text('Rs ${item['mrp']}', overflow: TextOverflow.ellipsis)),
                          SizedBox(width: 100, child: Text('Rs ${item['rate']}', overflow: TextOverflow.ellipsis)),
                          SizedBox(width: 160, child: Row(children: [
                            IconButton(tooltip: 'Decrease quantity', icon: const Icon(Icons.remove),
                              onPressed: (item['quantity'] as int) <= 1 ? null : () => _changeQuantity(index, -1)),
                            SizedBox(width: 60, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Text('${item['quantity']}', textAlign: TextAlign.center, overflow: TextOverflow.ellipsis),
                              Text('${item['_base_unit'] ?? 'unit'}', style: const TextStyle(fontSize: 10), overflow: TextOverflow.ellipsis),
                            ])),
                            IconButton(tooltip: 'Increase quantity', icon: const Icon(Icons.add),
                              onPressed: () => _changeQuantity(index, 1)),
                          ])),
                          SizedBox(width: 110, child: Text('Rs ${_amount(item)}',
                            overflow: TextOverflow.ellipsis)),
                          IconButton(tooltip: 'Edit medicine', icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _editItem(index)),
                          IconButton(tooltip: 'Remove medicine', icon: const Icon(Icons.delete_outline),
                            onPressed: () => setState(() { items.removeAt(index); error = null; })),
                        ]));
                      },
                    )),
                  ]),
                ),
              ),
            )),
          if (error != null) Padding(padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          const Divider(),
          Wrap(spacing: 16, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(width: 170, child: TextField(controller: discount,
              textInputAction: TextInputAction.next,
              decoration: InputDecoration(labelText: 'Bill discount', errorText: discountError),
              keyboardType: TextInputType.number, onChanged: (_) => setState(() {}))),
            SizedBox(width: 150, child: DropdownButtonFormField<String>(isExpanded: true, key: ValueKey(discountType), initialValue: discountType,
              decoration: const InputDecoration(labelText: 'Discount type'),
              items: const [DropdownMenuItem(value: 'amount', child: Text('Rs amount')),
                DropdownMenuItem(value: 'percent', child: Text('Percent %'))],
              onChanged: (value) => setState(() => discountType = value!))),
            if (totals != null) Text('Subtotal Rs ${centsText(totals['gross']!)}  |  Item discounts Rs ${centsText(totals['item_discount']!)}  |  Bill discount Rs ${centsText(totals['bill_discount']!)}'),
          ]),
          const SizedBox(height: 12),
          Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16, runSpacing: 12, children: [
              Text('${items.length} items  |  $units paid  |  $freeUnits free'),
              Text('Total: Rs ${totals == null ? '-' : centsText(totals['total']!)}', style: Theme.of(context).textTheme.titleLarge),
              OutlinedButton.icon(onPressed: items.isEmpty || saving || discountError != null ? null : _hold,
                icon: const Icon(Icons.pause_circle_outline), label: const Text('Hold bill')),
              FilledButton.icon(onPressed: items.isEmpty || saving || discountError != null ? null : _save,
                icon: saving ? const SizedBox(width: 18, height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
                label: Text(saving ? 'Saving...' : 'Save sale')),
            ]),
        ]),
      )),
    ));
  }
}
