import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../core/entry_filter.dart';
import '../core/formatters.dart';
import '../models/entry.dart';
import '../models/entry_group.dart';
import '../models/house.dart';
import '../widgets/entry_tile.dart';
import '../widgets/loading_month_box.dart';
import '../widgets/month_header.dart';

class MonthScreen extends StatefulWidget {
  final House house;
  final DateTime month;
  final List<EntryGroup> groups;
  final List<Entry> entries;
  final bool loading;
  final String? error;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
  final VoidCallback? onCurrentMonth;
  final Future<void> Function() onRefresh;
  final void Function(Entry entry) onEdit;

  const MonthScreen({
    super.key,
    required this.house,
    required this.month,
    required this.groups,
    required this.entries,
    required this.loading,
    required this.error,
    required this.onPreviousMonth,
    required this.onNextMonth,
    this.onCurrentMonth,
    required this.onRefresh,
    required this.onEdit,
  });

  @override
  State<MonthScreen> createState() => _MonthScreenState();
}

class _MonthScreenState extends State<MonthScreen> {
  final _searchController = TextEditingController();
  EntryFilter _filter = const EntryFilter();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _setFilter(EntryFilter filter) => setState(() => _filter = filter);

  void _clearFilters() {
    _searchController.clear();
    setState(() => _filter = EntryFilter(sort: _filter.sort));
  }

  @override
  Widget build(BuildContext context) {
    final groups = widget.groups;
    final entries = widget.entries;
    final loading = widget.loading;
    // A categoria escolhida pode não existir mais (troca de casa/remoção).
    if (_filter.groupId != null &&
        !groups.any((group) => group.id == _filter.groupId)) {
      _filter = _filter.copyWith(clearGroup: true);
    }
    final visible = _filter.apply(entries);

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: widget.onRefresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 168),
          children: [
            MonthHeader(
              month: widget.month,
              onPrevious: widget.onPreviousMonth,
              onNext: widget.onNextMonth,
              onCurrent: widget.onCurrentMonth,
            ),
            const SizedBox(height: 12),
            _FilterBar(
              controller: _searchController,
              filter: _filter,
              groups: groups,
              onChanged: _setFilter,
              onClear: _clearFilters,
            ),
            if (_filter.isActive && !(loading && entries.isEmpty))
              _FilterSummary(
                shown: visible.length,
                total: entries.length,
                amount: visible.where((e) => e.countsInPlanned).fold<double>(
                    0, (sum, e) => sum + (e.isIncome ? e.amount : -e.amount)),
                onClear: _clearFilters,
              ),
            const SizedBox(height: 4),
            if (loading)
              const LinearProgressIndicator(
                semanticsLabel: 'Atualizando os lançamentos',
              ),
            if (widget.error != null) _ErrorCard(message: widget.error!),
            // Enquanto o mês carrega, os grupos apareciam todos com R$ 0,00.
            if (loading && entries.isEmpty) ...[
              const SizedBox(height: 12),
              LoadingMonthBox(month: widget.month),
            ] else ...[
              ...groups.map((group) {
                final groupEntries = visible
                    .where((entry) => entry.groupId == group.id)
                    .toList();
                return _GroupSection(
                  title: group.name,
                  entries: groupEntries,
                  onRefresh: widget.onRefresh,
                  onEdit: widget.onEdit,
                );
              }),
              _entriesWithoutGroup(visible),
            ],
            if (!loading && entries.isEmpty) const _EmptyMonth(),
            if (!loading && entries.isNotEmpty && visible.isEmpty)
              _NoResults(onClear: _clearFilters),
          ],
        ),
      ),
    );
  }

  Widget _entriesWithoutGroup(List<Entry> entries) {
    final groupIds = widget.groups.map((g) => g.id).toSet();
    final loose = entries
        .where((entry) =>
            entry.groupId == null || !groupIds.contains(entry.groupId))
        .toList();
    if (loose.isEmpty) return const SizedBox.shrink();
    return _GroupSection(
      title: 'Sem grupo',
      entries: loose,
      onRefresh: widget.onRefresh,
      onEdit: widget.onEdit,
    );
  }
}

class _FilterBar extends StatelessWidget {
  final TextEditingController controller;
  final EntryFilter filter;
  final List<EntryGroup> groups;
  final ValueChanged<EntryFilter> onChanged;
  final VoidCallback onClear;

  const _FilterBar({
    required this.controller,
    required this.filter,
    required this.groups,
    required this.onChanged,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          textInputAction: TextInputAction.search,
          onChanged: (value) => onChanged(filter.copyWith(query: value)),
          decoration: InputDecoration(
            labelText: 'Buscar por nome ou valor',
            hintText: 'Ex.: luz ou 150,00',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: filter.query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Limpar busca',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      controller.clear();
                      onChanged(filter.copyWith(query: ''));
                    },
                  ),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: OriaTheme.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: OriaTheme.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _FilterLabel('TIPO DE LANÇAMENTO'),
              const SizedBox(height: 7),
              _SegmentedFilter<EntryTypeFilter>(
                selected: filter.type,
                options: const [
                  (EntryTypeFilter.all, 'Todos'),
                  (EntryTypeFilter.income, 'Entradas'),
                  (EntryTypeFilter.expense, 'Saídas'),
                ],
                onSelected: (value) => onChanged(filter.copyWith(type: value)),
              ),
              const SizedBox(height: 14),
              Divider(height: 1, color: OriaTheme.cardBorder),
              const SizedBox(height: 12),
              _FilterLabel('STATUS DO PAGAMENTO'),
              const SizedBox(height: 7),
              _SegmentedFilter<EntryStatusFilter>(
                selected: filter.status,
                options: const [
                  (EntryStatusFilter.all, 'Todos'),
                  (EntryStatusFilter.paid, 'Pagos'),
                  (EntryStatusFilter.pending, 'Pendentes'),
                ],
                onSelected: (value) =>
                    onChanged(filter.copyWith(status: value)),
              ),
              const SizedBox(height: 14),
              Divider(height: 1, color: OriaTheme.cardBorder),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      key: ValueKey('grupo-${filter.groupId}'),
                      initialValue: filter.groupId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Grupo',
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Todos'),
                        ),
                        ...groups.map(
                          (group) => DropdownMenuItem<String?>(
                            value: group.id,
                            child: Text(group.name,
                                overflow: TextOverflow.ellipsis),
                          ),
                        ),
                      ],
                      onChanged: (value) => onChanged(
                        value == null
                            ? filter.copyWith(clearGroup: true)
                            : filter.copyWith(groupId: value),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<EntrySort>(
                      key: ValueKey('ordem-${filter.sort}'),
                      initialValue: filter.sort,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Ordem',
                        isDense: true,
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: EntrySort.date,
                          child: Text('Data'),
                        ),
                        DropdownMenuItem(
                          value: EntrySort.amountDesc,
                          child: Text('Maior valor'),
                        ),
                        DropdownMenuItem(
                          value: EntrySort.title,
                          child: Text('Nome'),
                        ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          onChanged(filter.copyWith(sort: value));
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _FilterLabel extends StatelessWidget {
  final String text;

  const _FilterLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        color: OriaTheme.muted,
        fontSize: 10,
        fontWeight: FontWeight.w900,
        letterSpacing: 0.6,
      ),
    );
  }
}

class _SegmentedFilter<T> extends StatelessWidget {
  final T selected;
  final List<(T, String)> options;
  final ValueChanged<T> onSelected;

  const _SegmentedFilter({
    required this.selected,
    required this.options,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: OriaTheme.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final (value, label) in options)
            Expanded(
              child: _SegmentedFilterOption(
                label: label,
                selected: selected == value,
                onTap: () => onSelected(value),
              ),
            ),
        ],
      ),
    );
  }
}

class _SegmentedFilterOption extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _SegmentedFilterOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: selected ? OriaTheme.blueFill : Colors.transparent,
        borderRadius: BorderRadius.circular(11),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    color: selected ? Colors.white : OriaTheme.text,
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w900 : FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterSummary extends StatelessWidget {
  final int shown;
  final int total;
  final double amount;
  final VoidCallback onClear;

  const _FilterSummary({
    required this.shown,
    required this.total,
    required this.amount,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              liveRegion: true,
              child: Text(
                '$shown de $total lançamento(s) • saldo ${money(amount)}',
                style: TextStyle(
                  color: OriaTheme.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          TextButton(onPressed: onClear, child: const Text('Limpar filtros')),
        ],
      ),
    );
  }
}

class _NoResults extends StatelessWidget {
  final VoidCallback onClear;

  const _NoResults({required this.onClear});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: OriaTheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Column(
        children: [
          Text(
            'Nenhum lançamento encontrado com esses filtros.',
            textAlign: TextAlign.center,
            style:
                TextStyle(color: OriaTheme.muted, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          TextButton(onPressed: onClear, child: const Text('Limpar filtros')),
        ],
      ),
    );
  }
}

class _GroupSection extends StatelessWidget {
  final String title;
  final List<Entry> entries;
  final Future<void> Function() onRefresh;
  final void Function(Entry entry) onEdit;

  const _GroupSection({
    required this.title,
    required this.entries,
    required this.onRefresh,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();
    final counted = entries.where((entry) => entry.countsInPlanned);
    final mixed = entries.any((entry) => entry.isIncome) &&
        entries.any((entry) => entry.isExpense);
    final income = counted
        .where((entry) => entry.isIncome)
        .fold<double>(0, (total, entry) => total + entry.amount);
    final expenses = counted
        .where((entry) => entry.isExpense)
        .fold<double>(0, (total, entry) => total + entry.amount);
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Container(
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
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                if (income > 0) Text('Entradas ${money(income)}'),
                if (expenses > 0) Text('Saídas ${money(expenses)}'),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${entries.length} lançamento(s) no grupo',
              style: TextStyle(
                  color: OriaTheme.muted, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            for (final section in (mixed
                ? [
                    entries.where((e) => e.isIncome),
                    entries.where((e) => !e.isIncome)
                  ]
                : [entries])) ...[
              if (mixed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6, top: 4),
                  child: Text(section.first.isIncome
                      ? 'Entradas do grupo'
                      : 'Saídas do grupo'),
                ),
              for (final entry in section)
                EntryTile(
                    key: ValueKey(entry.id),
                    entry: entry,
                    onChanged: onRefresh,
                    onTap: () => onEdit(entry)),
            ],
          ],
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  final String message;

  const _ErrorCard({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12, top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: OriaTheme.errorSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: OriaTheme.errorBorder),
      ),
      child: Text(
        message,
        style: TextStyle(color: OriaTheme.danger, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _EmptyMonth extends StatelessWidget {
  const _EmptyMonth();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: OriaTheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Text(
        'Este mês ainda está vazio. Toque em + Novo e experimente registrar uma conta de luz de R\$ 150,00.',
        textAlign: TextAlign.center,
        style: TextStyle(
            color: OriaTheme.muted, fontWeight: FontWeight.w600, height: 1.4),
      ),
    );
  }
}
