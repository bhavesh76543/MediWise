enum AccountKind {
  customer('Customer'), supplier('Supplier');
  const AccountKind(this.label);
  final String label;
}

class PreviewAccount {
  const PreviewAccount({required this.id, required this.kind, required this.name,
    this.phone = '', this.email = '', this.address = '', this.registration = '',
    required this.openingDate, this.openingCents = 0, this.active = true});
  final String id;
  final AccountKind kind;
  final String name, phone, email, address, registration;
  final DateTime openingDate;
  final int openingCents;
  final bool active;

  PreviewAccount withId(String value) => PreviewAccount(id: value, kind: kind, name: name,
    phone: phone, email: email, address: address, registration: registration,
    openingDate: openingDate, openingCents: openingCents, active: active);
}

class PreviewLedgerEntry {
  const PreviewLedgerEntry({required this.date, required this.reference, required this.description,
    this.debitCents = 0, this.creditCents = 0});
  final DateTime date;
  final String reference, description;
  final int debitCents, creditCents;
}

class LedgerRow {
  const LedgerRow(this.entry, this.balanceCents);
  final PreviewLedgerEntry entry;
  final int balanceCents;
}

class LedgerPeriod {
  const LedgerPeriod({required this.openingCents, required this.closingCents,
    required this.debitCents, required this.creditCents, required this.rows});
  final int openingCents, closingCents, debitCents, creditCents;
  final List<LedgerRow> rows;
}

DateTime accountDay(DateTime value) => DateTime(value.year, value.month, value.day);
String accountDate(DateTime value) => value.toIso8601String().substring(0, 10);
String accountMoney(int cents) => 'Rs ${cents.abs() ~/ 100}.${(cents.abs() % 100).toString().padLeft(2, '0')}';
String accountBalance(int cents) => '${accountMoney(cents)}${cents == 0 ? '' : cents > 0 ? ' Dr' : ' Cr'}';

int parseAccountMoney(String value) {
  if (!RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(value.trim())) {
    throw const FormatException('Enter an amount with up to 2 decimals');
  }
  final parts = value.trim().split('.');
  return int.parse(parts[0]) * 100 + (parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0')));
}

LedgerPeriod ledgerPeriod(PreviewAccount account, List<PreviewLedgerEntry> entries,
    {DateTime? from, DateTime? to}) {
  final start = accountDay(from ?? account.openingDate);
  final end = accountDay(to ?? DateTime(2100, 12, 31));
  if (start.isBefore(accountDay(account.openingDate)) || end.isBefore(start)) {
    throw ArgumentError('Ledger range must start on or after the opening date');
  }
  final ordered = entries.indexed.toList()..sort((a, b) {
    final order = a.$2.date.compareTo(b.$2.date);
    return order != 0 ? order : a.$1.compareTo(b.$1);
  });
  var opening = account.openingCents;
  var balance = opening;
  var debit = 0;
  var credit = 0;
  final rows = <LedgerRow>[];
  for (final (_, entry) in ordered) {
    final date = accountDay(entry.date);
    if (date.isAfter(end)) break;
    balance += entry.debitCents - entry.creditCents;
    if (date.isBefore(start)) {
      opening = balance;
    } else {
      debit += entry.debitCents;
      credit += entry.creditCents;
      rows.add(LedgerRow(entry, balance));
    }
  }
  return LedgerPeriod(openingCents: opening, closingCents: balance,
    debitCents: debit, creditCents: credit, rows: List.unmodifiable(rows));
}
