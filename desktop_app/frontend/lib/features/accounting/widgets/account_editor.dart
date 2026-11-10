import 'package:flutter/material.dart';
import 'package:mediwise_pc/features/accounting/models/account.dart';

class AccountEditor extends StatefulWidget {
  const AccountEditor({super.key, this.account, this.lockKind = false, this.firstEntryDate, this.onApply});
  final PreviewAccount? account;
  final bool lockKind;
  final DateTime? firstEntryDate;
  final ValueChanged<PreviewAccount>? onApply;
  @override
  State<AccountEditor> createState() => _AccountEditorState();
}

class _AccountEditorState extends State<AccountEditor> {
  final form = GlobalKey<FormState>();
  String? error;
  late AccountKind kind = widget.account?.kind ?? AccountKind.customer;
  late bool active = widget.account?.active ?? true;
  late bool debit = (widget.account?.openingCents ?? 0) >= 0;
  late DateTime openingDate = widget.account?.openingDate ?? accountDay(DateTime.now());
  late final fields = <String, TextEditingController>{
    'name': TextEditingController(text: widget.account?.name ?? ''),
    'phone': TextEditingController(text: widget.account?.phone ?? ''),
    'email': TextEditingController(text: widget.account?.email ?? ''),
    'address': TextEditingController(text: widget.account?.address ?? ''),
    'registration': TextEditingController(text: widget.account?.registration ?? ''),
    'opening': TextEditingController(text: accountMoney(widget.account?.openingCents ?? 0).substring(3)),
  };

  @override
  void dispose() { for (final controller in fields.values) { controller.dispose(); } super.dispose(); }

  Future<void> _date() async {
    final date = await showDatePicker(context: context, initialDate: openingDate,
      firstDate: DateTime(2000), lastDate: widget.firstEntryDate ?? DateTime(2100, 12, 31));
    if (date != null && mounted) setState(() => openingDate = date);
  }

  void _save() {
    if (!form.currentState!.validate()) {
      setState(() => error = 'Check the account name and opening balance');
      return;
    }
    final opening = parseAccountMoney(fields['opening']!.text);
    final account = PreviewAccount(id: widget.account?.id ?? '', kind: kind,
      name: fields['name']!.text.trim(), phone: fields['phone']!.text.trim(),
      email: fields['email']!.text.trim(), address: fields['address']!.text.trim(),
      registration: fields['registration']!.text.trim(), openingDate: openingDate,
      openingCents: debit ? opening : -opening, active: active);
    try {
      widget.onApply?.call(account);
      Navigator.pop(context, account);
    } on FormatException catch (exception) { setState(() => error = exception.message); }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.account == null ? 'New preview account' : 'Edit preview account'),
    content: SizedBox(width: 520, child: SingleChildScrollView(child: Form(key: form,
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SegmentedButton<AccountKind>(segments: const [
          ButtonSegment(value: AccountKind.customer, label: Text('Customer'), icon: Icon(Icons.person_outline)),
          ButtonSegment(value: AccountKind.supplier, label: Text('Supplier'), icon: Icon(Icons.local_shipping_outlined)),
        ], selected: {kind}, onSelectionChanged: widget.lockKind ? null : (values) => setState(() => kind = values.first)),
        const SizedBox(height: 12),
        for (final entry in {'name': ('Account name', 200), 'phone': ('Phone', 50), 'email': ('Email', 150),
          'address': ('Address', 500), 'registration': ('Registration / licence', 150)}.entries)
          TextFormField(controller: fields[entry.key], maxLength: entry.value.$2,
            maxLines: entry.key == 'address' ? 2 : 1,
            decoration: InputDecoration(labelText: entry.value.$1, counterText: ''),
            validator: (value) => entry.key == 'name' && (value?.trim().isEmpty ?? true) ? 'Account name is required' : null),
        const SizedBox(height: 12),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: TextFormField(controller: fields['opening'], keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Opening balance (Rs)'),
            validator: (value) { try { parseAccountMoney(value ?? ''); return null; }
              on FormatException catch (error) { return error.message; } })),
          const SizedBox(width: 12),
          SizedBox(width: 115, child: DropdownButtonFormField<bool>(initialValue: debit, isExpanded: true,
            decoration: const InputDecoration(labelText: 'Side'), items: const [
              DropdownMenuItem(value: true, child: Text('Debit')), DropdownMenuItem(value: false, child: Text('Credit'))],
            onChanged: (value) => setState(() => debit = value!))),
        ]),
        ListTile(contentPadding: EdgeInsets.zero, title: const Text('Opening date'), subtitle: Text(accountDate(openingDate)),
          trailing: IconButton(tooltip: 'Choose opening date', onPressed: _date, icon: const Icon(Icons.calendar_today_outlined))),
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Active account'), value: active,
          onChanged: (value) => setState(() => active = value)),
      ])))),
    actions: [
      if (error != null) SizedBox(width: 440, child: Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: _save, child: const Text('Apply to preview'))],
  );
}
