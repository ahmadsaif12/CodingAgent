import '../../models/ledger_entry.dart';

/// Sample ledger response exactly as returned by the API
/// (`MESSAGE` / `STATUS_CODE` / `data` envelope).
///
/// There is no ledger endpoint in this repo yet, so the Ledgers screen
/// runs on this bundled sample. To go live, fetch the real response and
/// pass `LedgerEntry.listFromResponseJson(decoded)` to `LedgerScreen` —
/// the dynamic dropdowns rebuild themselves from whatever data arrives.
const sampleLedgerResponse = <String, dynamic>{
  'MESSAGE': 'Succesfully',
  'STATUS_CODE': 200,
  'data': [
    {
      'Voucher Number': '',
      'Date': null,
      'Nepali Miti': '',
      'Nepali Month': '',
      'Source': 'Opening Stock',
      'Catagory': 'Other',
      'Account Group': 'Expenditure',
      'Type': 'Expenditure',
      'Code': 'A000000006',
      'Ledger': 'Opening Stock P/L',
      'Debit Amount': 304062354.709258,
      'Credit Amount': 0,
    },
    {
      'Voucher Number': '',
      'Date': null,
      'Nepali Miti': '',
      'Nepali Month': '',
      'Source': 'Closing Stock Profit and Loss',
      'Catagory': 'Other',
      'Account Group': 'Income',
      'Type': 'Income',
      'Code': 'A000000004',
      'Ledger': 'Closing Stock P/L',
      'Debit Amount': 357148786.984601,
      'Credit Amount': 0,
    },
  ],
};

final sampleLedgerEntries = LedgerEntry.listFromResponseJson(
  sampleLedgerResponse,
);
