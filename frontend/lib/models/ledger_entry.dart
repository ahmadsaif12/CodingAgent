/// One row of the ledger/voucher JSON response, e.g.
/// `{"MESSAGE": "Succesfully", "STATUS_CODE": 200, "data": [ {...}, {...} ]}`.
///
/// Field names below mirror the API keys exactly — including the API's
/// `Catagory` spelling — so `fromJson` is a direct map lookup.
class LedgerEntry {
  final String voucherNumber;
  final String date;
  final String nepaliMiti;
  final String nepaliMonth;
  final String source;
  final String category;
  final String accountGroup;
  final String type;
  final String code;
  final String ledger;
  final double debitAmount;
  final double creditAmount;

  const LedgerEntry({
    required this.voucherNumber,
    required this.date,
    required this.nepaliMiti,
    required this.nepaliMonth,
    required this.source,
    required this.category,
    required this.accountGroup,
    required this.type,
    required this.code,
    required this.ledger,
    required this.debitAmount,
    required this.creditAmount,
  });

  static String _str(dynamic v) => v?.toString().trim() ?? '';

  static double _amount(dynamic v) {
    if (v is num) return v.toDouble();
    return double.tryParse(v?.toString() ?? '') ?? 0;
  }

  factory LedgerEntry.fromJson(Map<String, dynamic> json) => LedgerEntry(
    voucherNumber: _str(json['Voucher Number']),
    date: _str(json['Date']),
    nepaliMiti: _str(json['Nepali Miti']),
    nepaliMonth: _str(json['Nepali Month']),
    source: _str(json['Source']),
    category: _str(json['Catagory']),
    accountGroup: _str(json['Account Group']),
    type: _str(json['Type']),
    code: _str(json['Code']),
    ledger: _str(json['Ledger']),
    debitAmount: _amount(json['Debit Amount']),
    creditAmount: _amount(json['Credit Amount']),
  );

  /// Parses the full API envelope (`{"data": [...]}`) or a bare list.
  /// Non-map rows are skipped; anything unrecognised yields an empty list.
  static List<LedgerEntry> listFromResponseJson(dynamic decoded) {
    final dynamic rows = decoded is Map ? decoded['data'] : decoded;
    if (rows is! List) return const [];
    return [
      for (final row in rows)
        if (row is Map) LedgerEntry.fromJson(Map<String, dynamic>.from(row)),
    ];
  }
}
