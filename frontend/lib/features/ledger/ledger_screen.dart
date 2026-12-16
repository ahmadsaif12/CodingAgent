import 'package:material_ui/material_ui.dart';

import '../../core/ledger/ledger_filter.dart';
import '../../core/ledger/sample_ledger_data.dart';
import '../../models/ledger_entry.dart';

/// Dynamic ledger filter: every dropdown is built from the distinct
/// values present in [entries] (any ledger in the data is selectable),
/// and the list/totals update as the user picks.
class LedgerScreen extends StatefulWidget {
  /// Rows to filter. Defaults to the bundled sample response; pass a
  /// real API response via `LedgerEntry.listFromResponseJson(...)`.
  final List<LedgerEntry>? entries;

  const LedgerScreen({super.key, this.entries});

  @override
  State<LedgerScreen> createState() => _LedgerScreenState();
}

class _LedgerScreenState extends State<LedgerScreen> {
  final _search = TextEditingController();
  String? _ledger;
  String? _category;
  String? _type;
  String? _accountGroup;
  String? _source;

  late final List<LedgerEntry> _entries = widget.entries ?? sampleLedgerEntries;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool get _hasFilter =>
      _ledger != null ||
      _category != null ||
      _type != null ||
      _accountGroup != null ||
      _source != null ||
      _search.text.trim().isNotEmpty;

  void _clear() {
    setState(() {
      _ledger = _category = _type = _accountGroup = _source = null;
      _search.clear();
    });
  }

  Widget _dropdown({
    required String label,
    required List<String> options,
    required String? value,
    required ValueChanged<String?> onChanged,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<String?>(
      // Keyed by value so "Clear" (initialValue only applies once) resets it.
      key: ValueKey('$label:$value'),
      initialValue: value,
      decoration: InputDecoration(labelText: label),
      items: [
        DropdownMenuItem<String?>(value: null, child: Text('All $label')),
        for (final o in options)
          DropdownMenuItem<String?>(value: o, child: Text(o)),
      ],
      onChanged: (v) => setState(() => onChanged(v)),
    ),
  );

  String _show(String v) => v.isEmpty ? '—' : v;

  @override
  Widget build(BuildContext context) {
    final filtered = applyLedgerFilter(
      _entries,
      ledger: _ledger,
      category: _category,
      type: _type,
      accountGroup: _accountGroup,
      source: _source,
      query: _search.text,
    );
    final totals = ledgerTotals(filtered);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Ledgers')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _search,
            decoration: const InputDecoration(
              labelText: 'Search ledger / code / voucher',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 16),
          _dropdown(
            label: 'Ledger',
            options: ledgerOptions(_entries),
            value: _ledger,
            onChanged: (v) => _ledger = v,
          ),
          _dropdown(
            label: 'Category',
            options: categoryOptions(_entries),
            value: _category,
            onChanged: (v) => _category = v,
          ),
          _dropdown(
            label: 'Type',
            options: typeOptions(_entries),
            value: _type,
            onChanged: (v) => _type = v,
          ),
          _dropdown(
            label: 'Account Group',
            options: accountGroupOptions(_entries),
            value: _accountGroup,
            onChanged: (v) => _accountGroup = v,
          ),
          _dropdown(
            label: 'Source',
            options: sourceOptions(_entries),
            value: _source,
            onChanged: (v) => _source = v,
          ),
          if (_hasFilter)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _clear,
                icon: const Icon(Icons.clear),
                label: const Text('Clear filters'),
              ),
            ),
          Text(
            '${filtered.length} of ${_entries.length} entries • '
            'Debit ${totals.debit.toStringAsFixed(2)} • '
            'Credit ${totals.credit.toStringAsFixed(2)}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const Divider(height: 24),
          if (filtered.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 24),
              child: Text('No entries match the selected filters.'),
            )
          else
            for (final e in filtered)
              Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              _show(e.ledger),
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                          ),
                          Text('Code: ${_show(e.code)}'),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${_show(e.type)} • ${_show(e.category)} • ${_show(e.accountGroup)}',
                      ),
                      Text('Source: ${_show(e.source)}'),
                      Text(
                        'Voucher: ${_show(e.voucherNumber)} • Date: ${_show(e.date)} • '
                        'Nepali Miti: ${_show(e.nepaliMiti)} • Month: ${_show(e.nepaliMonth)}',
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Debit ${e.debitAmount.toStringAsFixed(2)}',
                            style: TextStyle(color: scheme.error),
                          ),
                          Text('Credit ${e.creditAmount.toStringAsFixed(2)}'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}
