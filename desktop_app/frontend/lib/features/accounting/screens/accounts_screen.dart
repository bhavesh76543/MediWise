import 'package:flutter/material.dart';
import 'package:mediwise_pc/features/accounting/data/accounting_preview_store.dart';
import 'package:mediwise_pc/features/accounting/models/account.dart';
import 'package:mediwise_pc/features/accounting/screens/account_detail_screen.dart';
import 'package:mediwise_pc/features/accounting/widgets/account_editor.dart';
import 'package:mediwise_pc/features/accounting/widgets/accounting_preview_notice.dart';

class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key, required this.store});
  final AccountingPreviewStore store;
  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  final search = TextEditingController();
  String kind = 'All';
  String balanceFilter = 'All balances';
  bool includeInactive = false;

  @override
  void dispose() { search.dispose(); super.dispose(); }

  Future<void> _add() async {
    await showDialog<PreviewAccount>(context: context,
      builder: (_) => AccountEditor(onApply: widget.store.save));
  }

  Future<void> _reset() async {
    final reset = await showDialog<bool>(context: context, builder: (context) => AlertDialog(
      title: const Text('Reset accounting preview?'),
      content: const Text('Session-only account changes will be discarded. Real records are not affected.'),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Reset preview'))]));
    if (reset == true && mounted) widget.store.reset();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(animation: widget.store, builder: (context, _) {
    final query = search.text.trim().toLowerCase();
    final accounts = widget.store.accounts.where((account) {
      final balance = widget.store.balance(account);
      return (includeInactive || account.active) && (kind == 'All' || kind == account.kind.label) &&
        [account.name, account.phone, account.email, account.registration].any((value) => value.toLowerCase().contains(query)) &&
        (balanceFilter == 'All balances' || (balanceFilter == 'Debit balances' && balance > 0) ||
          (balanceFilter == 'Credit balances' && balance < 0) || (balanceFilter == 'Zero balances' && balance == 0));
    }).toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final debit = accounts.fold<int>(0, (sum, account) => sum + (widget.store.balance(account) > 0 ? widget.store.balance(account) : 0));
    final credit = accounts.fold<int>(0, (sum, account) => sum + (widget.store.balance(account) < 0 ? -widget.store.balance(account) : 0));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const AccountingPreviewNotice(),
      Padding(padding: const EdgeInsets.fromLTRB(24, 24, 24, 16), child: Wrap(
        alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 12, children: [
          const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Accounts', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
            SizedBox(height: 4),
            Text('Customers and suppliers', style: TextStyle(fontSize: 13, color: Color(0xFF687580))),
          ]),
          Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            IconButton(tooltip: 'Reset accounting preview', onPressed: _reset, icon: const Icon(Icons.restart_alt)),
            FilledButton.icon(onPressed: _add, icon: const Icon(Icons.person_add_alt_outlined), label: const Text('Add account')),
          ]),
        ])),
      Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Wrap(spacing: 16, runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center, children: [
          SegmentedButton<String>(segments: const [ButtonSegment(value: 'All', label: Text('All')),
            ButtonSegment(value: 'Customer', label: Text('Customers')), ButtonSegment(value: 'Supplier', label: Text('Suppliers'))],
            selected: {kind}, onSelectionChanged: (values) => setState(() => kind = values.first)),
          Row(mainAxisSize: MainAxisSize.min, children: [Checkbox(value: includeInactive,
            onChanged: (value) => setState(() => includeInactive = value!)), const Text('Include inactive')]),
        ])),
      Padding(padding: const EdgeInsets.all(24), child: Row(children: [
        Expanded(child: TextField(controller: search, onChanged: (_) => setState(() {}),
          decoration: InputDecoration(hintText: 'Name, phone, email or registration', prefixIcon: const Icon(Icons.search),
            border: const OutlineInputBorder(), isDense: true,
            suffixIcon: search.text.isEmpty ? null : IconButton(tooltip: 'Clear account search', icon: const Icon(Icons.close),
              onPressed: () => setState(() => search.clear()))))),
        const SizedBox(width: 12),
        SizedBox(width: 185, child: DropdownButtonFormField<String>(initialValue: balanceFilter, isExpanded: true,
          decoration: const InputDecoration(labelText: 'Balance'),
          items: ['All balances', 'Debit balances', 'Credit balances', 'Zero balances']
            .map((value) => DropdownMenuItem(value: value, child: Text(value))).toList(),
          onChanged: (value) => setState(() => balanceFilter = value!))),
      ])),
      Padding(padding: const EdgeInsets.fromLTRB(24, 0, 24, 16), child: Wrap(spacing: 24, runSpacing: 8, children: [
        Text('${accounts.length} accounts'), Text('Debit balances: ${accountMoney(debit)}'), Text('Credit balances: ${accountMoney(credit)}'),
      ])),
      Expanded(child: accounts.isEmpty ? const Center(child: Text('No matching accounts'))
        : LayoutBuilder(builder: (context, constraints) => SingleChildScrollView(scrollDirection: Axis.horizontal,
          child: SizedBox(width: constraints.maxWidth < 780 ? 780 : constraints.maxWidth,
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 24), child: Column(children: [
              Container(height: 42, padding: const EdgeInsets.symmetric(horizontal: 12),
                color: const Color(0xFFEBEFF2), child: const Row(children: [Expanded(child: Text('Account')),
                SizedBox(width: 100, child: Text('Type')), SizedBox(width: 140, child: Text('Phone')),
                SizedBox(width: 160, child: Text('Current balance', textAlign: TextAlign.right)), SizedBox(width: 40)])),
              const Divider(height: 1),
              Expanded(child: ListView.separated(itemCount: accounts.length, separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final account = accounts[index];
                  return Material(color: Colors.white, child: InkWell(onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) =>
                    AccountDetailScreen(store: widget.store, accountId: account.id))),
                    child: Container(height: 68, padding: const EdgeInsets.symmetric(horizontal: 12), child: Row(children: [
                      Expanded(child: Padding(padding: const EdgeInsets.only(right: 12), child: Column(
                        mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(account.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                          if (!account.active) const Text('Inactive', style: TextStyle(fontSize: 12)),
                        ]))),
                      SizedBox(width: 100, child: Text(account.kind.label)),
                      SizedBox(width: 140, child: Text(account.phone.isEmpty ? '-' : account.phone, maxLines: 1, overflow: TextOverflow.ellipsis)),
                      SizedBox(width: 160, child: Text(accountBalance(widget.store.balance(account)), textAlign: TextAlign.right)),
                      const SizedBox(width: 40, child: Icon(Icons.chevron_right)),
                    ]))));
                })),
            ])),
          ),
        ))),
    ]);
  });
}
