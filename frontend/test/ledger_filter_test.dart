import 'package:material_ui/material_ui.dart' show MaterialApp;
import 'package:flutter_test/flutter_test.dart';
import 'package:frontend/core/ledger/ledger_filter.dart';
import 'package:frontend/core/ledger/sample_ledger_data.dart';
import 'package:frontend/features/ledger/ledger_screen.dart';
import 'package:frontend/models/ledger_entry.dart';

LedgerEntry entry({
  String ledger = 'Cash In Hand',
  String type = 'Income',
  num debit = 0,
  num credit = 0,
}) => LedgerEntry.fromJson({
  'Source': 'Test',
  'Catagory': 'Other',
  'Account Group': 'Income',
  'Type': type,
  'Code': 'X1',
  'Ledger': ledger,
  'Debit Amount': debit,
  'Credit Amount': credit,
});

void main() {
  test('parses the API envelope, including Catagory and amounts', () {
    final entries = LedgerEntry.listFromResponseJson(sampleLedgerResponse);
    expect(entries, hasLength(2));
    expect(entries[0].ledger, 'Opening Stock P/L');
    expect(entries[0].category, 'Other');
    expect(entries[0].debitAmount, closeTo(304062354.709258, 1e-6));
    expect(entries[1].ledger, 'Closing Stock P/L');
    expect(entries[1].accountGroup, 'Income');
  });

  test('options are derived dynamically from the data', () {
    final entries = [entry(), entry(ledger: 'Bank'), entry()];
    expect(ledgerOptions(entries), ['Bank', 'Cash In Hand']);
    expect(typeOptions(entries), ['Income']);
  });

  test('filter by a single ledger, and by ledger + type', () {
    final entries = sampleLedgerEntries;
    final opening = applyLedgerFilter(entries, ledger: 'Opening Stock P/L');
    expect(opening.map((e) => e.ledger), ['Opening Stock P/L']);

    final none = applyLedgerFilter(
      entries,
      ledger: 'Opening Stock P/L',
      type: 'Income',
    );
    expect(none, isEmpty);

    expect(applyLedgerFilter(entries), hasLength(2));
  });

  test('free-text query matches ledger/code case-insensitively', () {
    final hits = applyLedgerFilter(sampleLedgerEntries, query: 'closing');
    expect(hits.single.ledger, 'Closing Stock P/L');
    expect(
      applyLedgerFilter(sampleLedgerEntries, query: 'a000000006').single.code,
      'A000000006',
    );
  });

  test('totals sum debit and credit of the filtered rows', () {
    final totals = ledgerTotals(
      applyLedgerFilter(sampleLedgerEntries, type: 'Income'),
    );
    expect(totals.debit, closeTo(357148786.984601, 1e-6));
    expect(totals.credit, 0);
  });

  testWidgets('LedgerScreen lists entries from the sample data', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LedgerScreen()));
    await tester.pump();
    expect(find.text('Opening Stock P/L'), findsOneWidget);
    expect(find.textContaining('2 of 2 entries'), findsOneWidget);
  });
}
