import 'package:flutter/foundation.dart';
import 'package:mediwise_pc/features/accounting/models/account.dart';

class AccountingPreviewStore extends ChangeNotifier {
  AccountingPreviewStore() { reset(); }
  final _accounts = <PreviewAccount>[];
  final _entries = <String, List<PreviewLedgerEntry>>{};
  int _nextId = 1;

  List<PreviewAccount> get accounts => List.unmodifiable(_accounts);
  PreviewAccount? find(String id) {
    for (final account in _accounts) { if (account.id == id) return account; }
    return null;
  }
  List<PreviewLedgerEntry> entries(String id) => List.unmodifiable(_entries[id] ?? []);
  int balance(PreviewAccount account) => ledgerPeriod(account, entries(account.id)).closingCents;

  void save(PreviewAccount account) {
    if (_accounts.any((other) => other.id != account.id && other.kind == account.kind &&
        other.name.trim().toLowerCase() == account.name.trim().toLowerCase())) {
      throw const FormatException('An account with this name and type already exists');
    }
    final previous = find(account.id);
    final activity = entries(account.id);
    if (previous != null && activity.isNotEmpty && previous.kind != account.kind) {
      throw const FormatException('Account type cannot change when ledger entries exist');
    }
    if (activity.any((entry) => accountDay(entry.date).isBefore(accountDay(account.openingDate)))) {
      throw const FormatException('Opening date cannot be after a ledger entry');
    }
    if (account.id.isEmpty) {
      _accounts.add(account.withId('session-account-${_nextId++}'));
    } else {
      final index = _accounts.indexWhere((other) => other.id == account.id);
      if (index < 0) throw const FormatException('Account no longer exists');
      _accounts[index] = account;
    }
    notifyListeners();
  }

  void reset() {
    final opening = DateTime(2026, 10, 1);
    _accounts..clear()..addAll([
      PreviewAccount(id: 'demo-city', kind: AccountKind.customer, name: 'Demo City Pharmacy',
        phone: '0000000001', address: 'Sample customer address', openingDate: opening, openingCents: 100000),
      PreviewAccount(id: 'demo-health', kind: AccountKind.customer, name: 'Demo Health Medicals',
        phone: '0000000002', openingDate: opening),
      PreviewAccount(id: 'demo-metro', kind: AccountKind.supplier, name: 'Demo Metro Distributors',
        phone: '0000000003', address: 'Sample supplier address', openingDate: opening, openingCents: -200000),
      PreviewAccount(id: 'demo-regional', kind: AccountKind.supplier, name: 'Demo Regional Pharma',
        phone: '0000000004', openingDate: opening, openingCents: 50000),
    ]);
    _entries..clear()..addAll({
      'demo-city': [
        PreviewLedgerEntry(date: DateTime(2026, 10, 3), reference: 'DEMO-SALE-001', description: 'Sample sale bill', debitCents: 150000),
        PreviewLedgerEntry(date: DateTime(2026, 10, 12), reference: 'DEMO-REC-001', description: 'Sample customer receipt', creditCents: 80000),
      ],
      'demo-health': [
        PreviewLedgerEntry(date: DateTime(2026, 10, 6), reference: 'DEMO-SALE-002', description: 'Sample sale bill', debitCents: 300000),
        PreviewLedgerEntry(date: DateTime(2026, 10, 18), reference: 'DEMO-REC-002', description: 'Sample customer receipt', creditCents: 300000),
      ],
      'demo-metro': [
        PreviewLedgerEntry(date: DateTime(2026, 10, 4), reference: 'DEMO-PUR-001', description: 'Sample purchase bill', creditCents: 400000),
        PreviewLedgerEntry(date: DateTime(2026, 10, 16), reference: 'DEMO-PAY-001', description: 'Sample supplier payment', debitCents: 250000),
      ],
      'demo-regional': [
        PreviewLedgerEntry(date: DateTime(2026, 10, 9), reference: 'DEMO-PUR-002', description: 'Sample purchase bill', creditCents: 75000),
      ],
    });
    notifyListeners();
  }
}
