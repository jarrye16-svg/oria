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
import '../widgets/page_intro.dart';

class MonthScreen extends StatefulWidget {
  final House house;
  final DateTime month;
  final List<EntryGroup> groups;
  final List<Entry> entries;
  final bool loading;
  final String? error;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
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
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 120),
          children: [
            PageIntro(
              eyebrow: 'VISÃO DO MÊS',
              title: 'Fechamento mensal',
              subtitle:
                  'Confira grupos, totais e lançamentos da ${widget.house.name}.',
              trailing: IconButton.filledTonal(
                onPressed: widget.onRefresh,
                tooltip: 'Atualizar',
                icon: const Icon(Icons.refresh_rounded),
              ),
            ),
            const SizedBox(height: 12),
            MonthHeader(
              month: widget.month,
              onPrevious: widget.onPreviousMonth,
              onNext: widget.onNextMonth,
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
                amount: visible
                    .where((e) => e.countsInPlanned)
                    .fold<double>(0, (sum, e) => sum + (e.isIncome ? e.amount : -e.amount)),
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
                final groupEntries =
                    visible.where((entry) => entry.groupId == group.id).toList();
                final total = groupEntries
                    .where((e) => e.countsInPlanned)
                    .fold<double>(0, (sum, e) => sum + e.amount);
                return _GroupSection(
                  title: group.name,
                  total: total,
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
    final total = loose
        .where((e) => e.countsInPlanned)
        .fold<double>(0, (sum, e) => sum + e.amount);
    return _GroupSection(
      title: 'Sem grupo',
      total: total,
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
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _choice('Todos', filter.type == EntryTypeFilter.all,
                () => onChanged(filter.copyWith(type: EntryTypeFilter.all))),
            _choice('Entradas', filter.type == EntryTypeFilter.income,
                () => onChanged(filter.copyWith(type: EntryTypeFilter.income))),
            _choice('Saídas', filter.type == EntryTypeFilter.expense,
                () => onChanged(filter.copyWith(type: EntryTypeFilter.expense))),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _choice('Qualquer status', filter.status == EntryStatusFilter.all,
                () => onChanged(filter.copyWith(status: EntryStatusFilter.all))),
            _choice('Pagos', filter.status == EntryStatusFilter.paid,
                () => onChanged(filter.copyWith(status: EntryStatusFilter.paid))),
            _choice('Pendentes', filter.status == EntryStatusFilter.pending,
                () => onChanged(
                    filter.copyWith(status: EntryStatusFilter.pending))),
          ],
        ),
        const SizedBox(height: 10),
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
                      child: Text(group.name, overflow: TextOverflow.ellipsis),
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
                  if (value != null) onChanged(filter.copyWith(sort: value));
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _choice(String label, bool selected, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) => onTap(),
      selectedColor: OriaTheme.blueFill,
      backgroundColor: OriaTheme.surfaceAlt,
      side: BorderSide.none,
      labelStyle: TextStyle(
        // Mesmo padrão dos outros seletores: texto branco sobre blueFill.
        color: selected ? Colors.white : OriaTheme.blueDark,
        fontWeight: FontWeight.w800,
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
            style: TextStyle(color: OriaTheme.muted, fontWeight: FontWeight.w700),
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
  final double total;
  final List<Entry> entries;
  final Future<void> Function() onRefresh;
  final void Function(Entry entry) onEdit;

  const _GroupSection({
    required this.title,
    required this.total,
    required this.entries,
    required this.onRefresh,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) return const SizedBox.shrink();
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
                Text(
                  money(total),
                  style: TextStyle(
                      fontWeight: FontWeight.w900, color: OriaTheme.blueDark),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${entries.length} lançamento(s) no grupo',
              style: TextStyle(
                  color: OriaTheme.muted, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            ...entries.map(
              (entry) => EntryTile(
                // Sem chave, depois de apagar um item o estado de um
                // cartão (pago/salvando) passava para o vizinho.
                key: ValueKey(entry.id),
                entry: entry,
                onChanged: onRefresh,
                onTap: () => onEdit(entry),
              ),
            ),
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
        'Esse mês ainda está vazio. Adicione lançamentos pelo botão + e acompanhe tudo por aqui.',
        textAlign: TextAlign.center,
        style: TextStyle(
            color: OriaTheme.muted, fontWeight: FontWeight.w600, height: 1.4),
      ),
    );
  }
}
