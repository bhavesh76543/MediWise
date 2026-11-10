import 'package:flutter/material.dart';
import 'package:mediwise_pc/features/accounting/data/accounting_preview_store.dart';
import 'package:mediwise_pc/features/accounting/models/account.dart';
import 'package:mediwise_pc/features/accounting/widgets/account_editor.dart';
import 'package:mediwise_pc/features/accounting/widgets/accounting_preview_notice.dart';

class AccountDetailScreen extends StatefulWidget {
  const AccountDetailScreen({super.key, required this.store, required this.accountId});
  final AccountingPreviewStore store;
  final String accountId;
  @override
  State<AccountDetailScreen> createState() => _AccountDetailScreenState();
}

class _AccountDetailScreenState extends State<AccountDetailScreen> {
  DateTimeRange? range;

  Future<void> _edit(PreviewAccount account) async {
    final entries = widget.store.entries(account.id);
    final firstDate = entries.isEmpty ? null : entries.map((entry) => entry.date)
        .reduce((a, b) => a.isBefore(b) ? a : b);
    await showDialog<PreviewAccount>(context: context, builder: (_) => AccountEditor(
      account: account, lockKind: entries.isNotEmpty, firstEntryDate: firstDate,
      onApply: widget.store.save));
    if (mounted) setState(() => range = null);
  }

  Future<void> _dates(PreviewAccount account) async {
    final today = accountDay(DateTime.now());
    final selected = await showDateRangePicker(context: context, firstDate: account.openingDate,
      lastDate: DateTime(2100, 12, 31), initialDateRange: range ?? DateTimeRange(
        start: account.openingDate, end: today.isBefore(account.openingDate) ? account.openingDate : today));
    if (selected != null && mounted) setState(() => range = selected);
  }

  Widget _details(PreviewAccount account) => ListView(padding: const EdgeInsets.all(24), children: [
    for (final entry in {
      'Account name': account.name, 'Type': account.kind.label, 'Phone': account.phone,
      'Email': account.email, 'Address': account.address, 'Registration / licence': account.registration,
      'Opening date': accountDate(account.openingDate), 'Opening balance': accountBalance(account.openingCents),
      'Current balance': accountBalance(widget.store.balance(account)), 'Status': account.active ? 'Active' : 'Inactive',
    }.entries) Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Row(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 150, child: Text(entry.key, style: TextStyle(color: Colors.grey.shade700))),
        const SizedBox(width: 12), Expanded(child: SelectableText(entry.value.isEmpty ? '-' : entry.value)),
      ])),
  ]);

  void _entry(LedgerRow row) {
    showDialog<void>(context: context, builder: (context) => AlertDialog(
      title: Text(row.entry.reference),
      content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Sample ledger entry'), const SizedBox(height: 12),
          Text(accountDate(row.entry.date)), Text(row.entry.description), const SizedBox(height: 12),
          Text('Debit: ${accountMoney(row.entry.debitCents)}'), Text('Credit: ${accountMoney(row.entry.creditCents)}'),
          Text('Running balance: ${accountBalance(row.balanceCents)}'),
        ]))),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))],
    ));
  }

  Widget _ledger(PreviewAccount account) {
    final effectiveRange = range != null && range!.start.isBefore(account.openingDate) ? null : range;
    final period = ledgerPeriod(account, widget.store.entries(account.id),
      from: effectiveRange?.start, to: effectiveRange?.end);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.all(24), child: Wrap(spacing: 16, runSpacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center, children: [
          OutlinedButton.icon(onPressed: () => _dates(account), icon: const Icon(Icons.date_range_outlined),
            label: Text(effectiveRange == null ? 'All dates' : '${accountDate(effectiveRange.start)} to ${accountDate(effectiveRange.end)}')),
          if (effectiveRange != null) IconButton(tooltip: 'Clear date filter', icon: const Icon(Icons.close),
            onPressed: () => setState(() => range = null)),
          Text('Period debit: ${accountMoney(period.debitCents)}'),
          Text('Period credit: ${accountMoney(period.creditCents)}'),
        ])),
      Expanded(child: LayoutBuilder(builder: (context, constraints) => SingleChildScrollView(
        scrollDirection: Axis.horizontal, child: SizedBox(width: constraints.maxWidth < 940 ? 940 : constraints.maxWidth,
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Column(children: [
            const SizedBox(height: 42, child: Row(children: [
              SizedBox(width: 110, child: Text('Date')), SizedBox(width: 150, child: Text('Reference')),
              Expanded(child: Text('Particulars')), SizedBox(width: 120, child: Text('Debit (Rs)', textAlign: TextAlign.right)),
              SizedBox(width: 120, child: Text('Credit (Rs)', textAlign: TextAlign.right)),
              SizedBox(width: 150, child: Text('Balance', textAlign: TextAlign.right)),
            ])),
            const Divider(height: 1),
            Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Row(children: [
              Expanded(child: Text('Opening balance | ${accountDate(effectiveRange?.start ?? account.openingDate)}')),
              Text(accountBalance(period.openingCents), style: const TextStyle(fontWeight: FontWeight.w600)),
            ])),
            const Divider(height: 1),
            Expanded(child: period.rows.isEmpty ? const Center(child: Text('No entries in this period'))
              : ListView.separated(itemCount: period.rows.length, separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final row = period.rows[index];
                  return InkWell(onTap: () => _entry(row), child: SizedBox(height: 66, child: Row(children: [
                    SizedBox(width: 110, child: Text(accountDate(row.entry.date))),
                    SizedBox(width: 150, child: Padding(padding: const EdgeInsets.only(right: 12),
                      child: Text(row.entry.reference, maxLines: 2, overflow: TextOverflow.ellipsis))),
                    Expanded(child: Padding(padding: const EdgeInsets.only(right: 12),
                      child: Text(row.entry.description, maxLines: 2, overflow: TextOverflow.ellipsis))),
                    SizedBox(width: 120, child: Text(row.entry.debitCents == 0 ? '-' : accountMoney(row.entry.debitCents).substring(3), textAlign: TextAlign.right)),
                    SizedBox(width: 120, child: Text(row.entry.creditCents == 0 ? '-' : accountMoney(row.entry.creditCents).substring(3), textAlign: TextAlign.right)),
                    SizedBox(width: 150, child: Text(accountBalance(row.balanceCents), textAlign: TextAlign.right)),
                  ])));
                })),
          ])),
        ),
      ))),
      const Divider(height: 1),
      Padding(padding: const EdgeInsets.all(24), child: Align(alignment: Alignment.centerRight,
        child: Text('Closing balance: ${accountBalance(period.closingCents)}',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)))),
    ]);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: widget.store, builder: (context, _) {
    final account = widget.store.find(widget.accountId);
    if (account == null) {
      return Scaffold(appBar: AppBar(title: const Text('Account')),
        body: const Center(child: Text('This preview account no longer exists')));
    }
    return DefaultTabController(length: 2, child: Scaffold(
      appBar: AppBar(title: Text(account.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [IconButton(tooltip: 'Edit preview account', onPressed: () => _edit(account), icon: const Icon(Icons.edit_outlined))]),
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const AccountingPreviewNotice(),
        Padding(padding: const EdgeInsets.fromLTRB(24, 16, 24, 8), child: Wrap(spacing: 16, runSpacing: 8, children: [
          Text(account.kind.label), if (account.phone.isNotEmpty) Text(account.phone),
          Text(account.active ? 'Active' : 'Inactive'), Text(accountBalance(widget.store.balance(account)),
            style: const TextStyle(fontWeight: FontWeight.w600)),
        ])),
        const TabBar(tabs: [Tab(text: 'Ledger'), Tab(text: 'Account details')]),
        Expanded(child: TabBarView(children: [_ledger(account), _details(account)])),
      ]),
    ));
  });
}
