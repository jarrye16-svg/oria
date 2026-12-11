import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../core/formatters.dart';
import '../models/entry.dart';
import '../models/entry_group.dart';
import '../models/house.dart';
import '../services/entry_service.dart';
import '../widgets/entry_tile.dart';
import '../widgets/month_header.dart';

class ExpenseEntriesScreen extends StatefulWidget {
  final bool paidOnly;
  final House house;
  final DateTime month;
  final List<Entry> entries;
  final List<EntryGroup> groups;
  final Future<void> Function() onRefresh;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
  final Future<void> Function(Entry entry) onEdit;

  const ExpenseEntriesScreen({
    super.key,
    required this.paidOnly,
    required this.house,
    required this.month,
    required this.entries,
    required this.groups,
    required this.onRefresh,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.onEdit,
  });

  @override
  State<ExpenseEntriesScreen> createState() => _ExpenseEntriesScreenState();
}

class _ExpenseEntriesScreenState extends State<ExpenseEntriesScreen> {
  final _entryService = EntryService();

  late DateTime _month;
  late List<Entry> _entries;
  bool _loading = false;
  int _reloadRequest = 0;

  @override
  void initState() {
    super.initState();
    _month = widget.month;
    _entries = List<Entry>.from(widget.entries);
  }

  Future<void> _reloadLocal([int delta = 0]) async {
    if (!mounted || (_loading && delta != 0)) return;
    // Cada recarga tem um número: só a mais recente atualiza a tela. Antes,
    // uma recarga pedida durante outra era ignorada e a lista ficava velha.
    final request = ++_reloadRequest;
    final target = DateTime(_month.year, _month.month + delta);
    setState(() => _loading = true);

    try {
      final latest = await _entryService.getEntries(
        houseId: widget.house.id,
        month: target,
      );

      if (!mounted || request != _reloadRequest) return;

      setState(() {
        _entries = latest;
        _month = target;
        _loading = false;
      });

      if (delta < 0) widget.onPreviousMonth();
      if (delta > 0) widget.onNextMonth();
      if (delta == 0) await widget.onRefresh();
    } catch (_) {
      if (!mounted || request != _reloadRequest) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Não foi possível atualizar as despesas. Tente novamente.')));
    }
  }

  Future<void> _edit(Entry entry) async {
    await widget.onEdit(entry);
    await _reloadLocal();
  }

  @override
  Widget build(BuildContext context) {
    final paid = widget.paidOnly;
    final title = paid ? 'Pago no mês' : 'Saídas';
    final accent = paid ? OriaTheme.success : OriaTheme.accentAlt;
    final expenses = _entries
        .where((entry) =>
            entry.countsInPlanned &&
            entry.isExpense &&
            (!paid || entry.isPaid) &&
            entry.houseId == widget.house.id &&
            entry.competenceMonth.year == _month.year &&
            entry.competenceMonth.month == _month.month)
        .toList();

    final total = expenses.fold<double>(0, (sum, entry) => sum + entry.amount);

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _reloadLocal,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 110),
            children: [
              Text(
                widget.house.name,
                style: TextStyle(
                  color: OriaTheme.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              MonthHeader(
                month: _month,
                onPrevious: () => _reloadLocal(-1),
                onNext: () => _reloadLocal(1),
              ),
              const SizedBox(height: 16),
              if (_loading) const LinearProgressIndicator(),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: OriaTheme.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: OriaTheme.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: paid
                              ? OriaTheme.successSoft
                              : OriaTheme.blueSoft,
                          child: Icon(
                            paid
                                ? Icons.verified_rounded
                                : Icons.north_east_rounded,
                            color: accent,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                expenses.length == 1
                                    ? '1 despesa'
                                    : '${expenses.length} despesas',
                                style: TextStyle(
                                  color: OriaTheme.muted,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      money(total),
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      paid
                          ? 'Despesas marcadas como pagas'
                          : 'Despesas pagas e em aberto',
                      style: TextStyle(
                        color: OriaTheme.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              if (expenses.isEmpty)
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: OriaTheme.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: OriaTheme.cardBorder),
                  ),
                  child: Text(
                    paid
                        ? 'Nenhum item pago neste mês ainda.'
                        : 'Nenhuma despesa neste mês.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: OriaTheme.muted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
                ...expenses.map(
                  (entry) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: IgnorePointer(
                        ignoring: _loading,
                        child: EntryTile(
                          key: ValueKey(entry.id),
                          entry: entry,
                          onChanged: _reloadLocal,
                          onTap: () => _edit(entry),
                        )),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
