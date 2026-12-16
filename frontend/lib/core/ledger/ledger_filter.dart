import '../../models/ledger_entry.dart';

/// Distinct, non-empty values of [pick] across [entries], sorted.
///
/// This is what makes the filters dynamic: dropdown options are derived
/// from whatever ledgers/categories/... actually exist in the loaded
/// data, so any ledger returned by the API becomes filterable with no
/// code change.
List<String> distinctFieldValues(
  List<LedgerEntry> entries,
  String Function(LedgerEntry) pick,
) {
  final values = <String>{
    for (final e in entries)
      if (pick(e).trim().isNotEmpty) pick(e).trim(),
  }..removeWhere((v) => v.isEmpty);
  return values.toList()..sort();
}

List<String> ledgerOptions(List<LedgerEntry> entries) =>
    distinctFieldValues(entries, (e) => e.ledger);

List<String> categoryOptions(List<LedgerEntry> entries) =>
    distinctFieldValues(entries, (e) => e.category);

List<String> typeOptions(List<LedgerEntry> entries) =>
    distinctFieldValues(entries, (e) => e.type);

List<String> accountGroupOptions(List<LedgerEntry> entries) =>
    distinctFieldValues(entries, (e) => e.accountGroup);

List<String> sourceOptions(List<LedgerEntry> entries) =>
    distinctFieldValues(entries, (e) => e.source);

bool _matches(String? wanted, String actual) =>
    wanted == null || wanted.isEmpty || actual == wanted;

/// Filters [entries] by any combination of fields plus a free-text
/// [query] (case-insensitive substring over ledger/code/voucher/source).
/// Null or empty criteria match everything.
List<LedgerEntry> applyLedgerFilter(
  List<LedgerEntry> entries, {
  String? ledger,
  String? category,
  String? type,
  String? accountGroup,
  String? source,
  String? query,
}) {
  final q = query?.trim().toLowerCase() ?? '';
  return [
    for (final e in entries)
      if (_matches(ledger, e.ledger) &&
          _matches(category, e.category) &&
          _matches(type, e.type) &&
          _matches(accountGroup, e.accountGroup) &&
          _matches(source, e.source) &&
          (q.isEmpty ||
              [
                e.ledger,
                e.code,
                e.voucherNumber,
                e.source,
                e.nepaliMonth,
              ].join(' ').toLowerCase().contains(q)))
        e,
  ];
}

/// Debit/credit sums over [entries] (e.g. the currently filtered rows).
({double debit, double credit}) ledgerTotals(List<LedgerEntry> entries) {
  var debit = 0.0;
  var credit = 0.0;
  for (final e in entries) {
    debit += e.debitAmount;
    credit += e.creditAmount;
  }
  return (debit: debit, credit: credit);
}
