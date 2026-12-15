import '../widgets/oria_icon.dart';
import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../core/formatters.dart';
import '../core/status.dart';
import '../models/entry.dart';
import '../models/entry_group.dart';
import '../models/house.dart';
import '../services/entry_service.dart';
import '../widgets/entry_tile.dart';
import '../widgets/month_header.dart';
import '../widgets/scroll_aware_fab.dart';

class ModeEntriesScreen extends StatefulWidget {
  final House house;
  final DateTime month;
  final String mode;
  final List<Entry> entries;
  final List<EntryGroup> groups;
  final Future<void> Function() onRefresh;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
  final Future<void> Function(Entry entry) onEdit;
  final Future<void> Function() onAdd;

  const ModeEntriesScreen({
    super.key,
    required this.house,
    required this.month,
    required this.mode,
    required this.entries,
    required this.groups,
    required this.onRefresh,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.onEdit,
    required this.onAdd,
  });

  @override
  State<ModeEntriesScreen> createState() => _ModeEntriesScreenState();
}

class _ModeEntriesScreenState extends State<ModeEntriesScreen> {
  final _entryService = EntryService();

  // Esta tela é uma rota própria: a tela principal não a reconstrói quando
  // troca de mês. Por isso ela guarda o mês exibido e o sincroniza com a
  // tela principal (que é quem abre o formulário de "Nova ...").
  late DateTime _month;
  late List<Entry> _entries;
  bool _loading = false;
  int _reloadRequest = 0;
  final _fab = FabScrollController();

  @override
  void dispose() {
    _fab.dispose();
    super.dispose();
  }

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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não consegui atualizar a lista. Tente novamente.'),
        ),
      );
    }
  }

  Future<void> _add() async {
    await widget.onAdd();
    await _reloadLocal();
  }

  Future<void> _edit(Entry entry) async {
    await widget.onEdit(entry);
    await _reloadLocal();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _entries.where((entry) {
      final entryMode = _entryMode(entry);
      if (widget.mode == EntryMode.fixedExpense) {
        return entryMode == EntryMode.fixedExpense ||
            entryMode == EntryMode.financing;
      }
      return entryMode == widget.mode;
    }).toList();
    final total = filtered
        .where((entry) => entry.countsInPlanned)
        .fold<double>(0, (sum, entry) => sum + entry.amount);

    final paidCount = filtered.where((entry) => entry.isPaid).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(_simpleModeLabel(widget.mode)),
      ),
      floatingActionButton: ScrollAwareFab(
        controller: _fab,
        child: FloatingActionButton.extended(
          onPressed: _loading ? null : _add,
          icon: const Icon(Icons.add),
          label: Text('Nova ${_newLabel(widget.mode)}'),
        ),
      ),
      body: NotificationListener<ScrollNotification>(
        onNotification: _fab.handle,
        child: SafeArea(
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
                            backgroundColor: OriaTheme.avatarBg,
                            child: OriaIcon(
                              EntryMode.icon(widget.mode),
                              color: OriaTheme.blue,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _simpleModeLabel(widget.mode),
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${filtered.length} itens • $paidCount pagos',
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
                          color: OriaTheme.blueDark,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Total do mês nesta área',
                        style: TextStyle(
                          color: OriaTheme.muted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                if (filtered.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: OriaTheme.surface,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: OriaTheme.cardBorder),
                    ),
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: OriaTheme.avatarBg,
                          child: OriaIcon(
                            EntryMode.icon(widget.mode),
                            color: OriaTheme.blue,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Nenhum lançamento em ${_simpleModeLabel(widget.mode).toLowerCase()} neste mês.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: OriaTheme.muted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 14),
                        ElevatedButton.icon(
                          onPressed: _loading ? null : _add,
                          icon: const Icon(Icons.add),
                          label: Text('Criar ${_newLabel(widget.mode)}'),
                        ),
                      ],
                    ),
                  )
                else
                  ...filtered.map(
                    (entry) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: EntryTile(
                        key: ValueKey(entry.id),
                        entry: entry,
                        onChanged: _reloadLocal,
                        onTap: () => _edit(entry),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _simpleModeLabel(String mode) {
    switch (mode) {
      case EntryMode.fixedExpense:
        return 'Contas';
      default:
        return EntryMode.label(mode);
    }
  }

  String _newLabel(String mode) {
    switch (mode) {
      case EntryMode.income:
        return 'entrada';
      case EntryMode.cardInvoice:
        return 'compra/fatura';
      case EntryMode.financing:
        return 'parcela';
      case EntryMode.goalContribution:
        return 'aporte';
      default:
        return 'despesa';
    }
  }

  String _entryMode(Entry entry) {
    if (entry.isIncome) return EntryMode.income;
    if ((entry.mode ?? '').isNotEmpty && entry.mode != EntryMode.income)
      return entry.mode!;

    EntryGroup? group;
    for (final item in widget.groups) {
      if (item.id == entry.groupId) {
        group = item;
        break;
      }
    }

    final name = (group?.name ?? '').toLowerCase();

    if (name.contains('cart')) return EntryMode.cardInvoice;
    if (name.contains('moto') ||
        name.contains('carro') ||
        name.contains('financi')) return EntryMode.financing;
    if (name.contains('porquinho') || name.contains('meta'))
      return EntryMode.goalContribution;
    return EntryMode.fixedExpense;
  }
}
