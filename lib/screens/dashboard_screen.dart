import '../widgets/oria_icon.dart';
import 'package:flutter/material.dart';

import '../app/theme.dart';
import 'purchase_simulation.dart';
import '../core/formatters.dart';
import '../core/status.dart';
import '../models/entry.dart';
import '../models/entry_group.dart';
import '../models/house.dart';
import '../widgets/app_logo.dart';
import '../widgets/loading_month_box.dart';
import '../widgets/month_header.dart';
import '../widgets/summary_card.dart';

class DashboardScreen extends StatelessWidget {
  final House house;
  final DateTime month;
  final List<EntryGroup> groups;
  final List<Entry> entries;
  final bool loading;
  final String? error;
  final double goalContributions;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
  final Future<void> Function() onRefresh;
  final VoidCallback? onSwitchHouse;
  final VoidCallback onAdd;
  final void Function(String mode) onOpenMode;
  final void Function(String mode) onAddForMode;

  const DashboardScreen({
    super.key,
    required this.house,
    required this.month,
    required this.groups,
    required this.entries,
    required this.loading,
    required this.error,
    required this.goalContributions,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.onRefresh,
    this.onSwitchHouse,
    required this.onAdd,
    required this.onOpenMode,
    required this.onAddForMode,
  });

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isWide = width >= 980;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final cardExtent = (isWide ? 192.0 : 196.0) +
        (textScale - 1).clamp(0.0, double.infinity) * 90;

    final monthEntries =
        entries.where((entry) => entry.countsInPlanned).toList();

    final entradas = monthEntries
        .where((entry) => entry.isIncome)
        .fold<double>(0, (sum, entry) => sum + entry.amount);

    final entradasConfirmadas = monthEntries
        .where((entry) => entry.isIncome && entry.isPaid)
        .fold<double>(0, (sum, entry) => sum + entry.amount);

    final despesasPrevistas = monthEntries
        .where((entry) => entry.isExpense)
        .fold<double>(0, (sum, entry) => sum + entry.amount);

    final previsaoMes = entradas - despesasPrevistas;

    final pagoConfirmado = monthEntries
        .where((entry) => entry.isExpense && entry.isPaid)
        .fold<double>(0, (sum, entry) => sum + entry.amount);

    final saldoAtual = entradasConfirmadas - pagoConfirmado;
    final faltaPagar = monthEntries
        .where((entry) => entry.isExpense && !entry.isPaid)
        .fold<double>(0, (sum, entry) => sum + entry.amount);

    final cards = [
      SummaryCard(
        title: 'Entradas',
        value: money(entradas),
        subtitle: 'Receitas previstas',
        icon: OriaGlyph.income,
        success: entradas > 0,
        onTap: () => onOpenMode(EntryMode.income),
      ),
      SummaryCard(
        title: 'Saídas',
        value: money(despesasPrevistas),
        subtitle: 'Todas as despesas',
        onTap: () => onOpenMode('__expenses__'),
        icon: OriaGlyph.expense,
      ),
      SummaryCard(
        title: 'Pago no mês',
        value: money(pagoConfirmado),
        subtitle: 'Despesas pagas',
        icon: OriaGlyph.paid,
        onTap: () => onOpenMode('__paid__'),
      ),
      SummaryCard(
        title: 'Saldo previsto',
        value: money(previsaoMes),
        subtitle: 'Simular uma compra',
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                PurchaseSimulation(month: month, plannedBalance: previsaoMes),
          ),
        ),
        icon: OriaGlyph.balance,
        success: previsaoMes >= 0,
        danger: previsaoMes < 0,
      ),
    ];

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: onRefresh,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 168),
          children: [
            _HeroHeader(
              houseName: house.name,
              onRefresh: onRefresh,
              onSwitchHouse: onSwitchHouse,
            ),
            const SizedBox(height: 18),
            MonthHeader(
              month: month,
              onPrevious: onPreviousMonth,
              onNext: onNextMonth,
            ),
            const SizedBox(height: 18),
            if (loading)
              const LinearProgressIndicator(
                  semanticsLabel: 'Carregando os dados do mês'),
            // Sem dados ainda (troca de mês): aviso claro em vez de tela vazia.
            // Com dados na tela (atualização depois de salvar): mantém o
            // conteúdo visível e só mostra a barra acima.
            if (loading && entries.isEmpty) ...[
              const SizedBox(height: 16),
              LoadingMonthBox(month: month),
            ] else if (!loading && error != null) ...[
              _ErrorBox(message: error!),
              TextButton.icon(
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Tentar novamente')),
            ] else ...[
              GridView.builder(
                itemCount: cards.length,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: isWide ? 4 : (width < 340 ? 1 : 2),
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  mainAxisExtent: cardExtent,
                ),
                itemBuilder: (_, index) => cards[index],
              ),
              const SizedBox(height: 12),
              _PaymentProgress(
                  total: despesasPrevistas,
                  paid: pagoConfirmado,
                  remaining: faltaPagar,
                  realizedBalance: saldoAtual),
              const SizedBox(height: 24),
              const _SectionTitle(
                title: 'Áreas do mês',
                subtitle:
                    'Veja os lançamentos por Entradas, Contas, Cartões e Porquinho.',
              ),
              const SizedBox(height: 12),
              ..._homeModes.map((mode) {
                final modeEntries = monthEntries
                    .where((entry) => _entryMode(entry) == mode)
                    .toList();

                if (modeEntries.isEmpty &&
                    mode == EntryMode.goalContribution &&
                    goalContributions <= 0) {
                  return const SizedBox.shrink();
                }

                final total = mode == EntryMode.goalContribution
                    ? goalContributions
                    : modeEntries.fold<double>(
                        0,
                        (sum, entry) => sum + entry.amount,
                      );
                final paid = modeEntries.where((entry) => entry.isPaid).length;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _ModeShortcutCard(
                    mode: mode,
                    total: total,
                    count: modeEntries.length,
                    paid: paid,
                    onTap: () => onOpenMode(mode),
                    onAdd: () => onAddForMode(mode),
                  ),
                );
              }),
              const SizedBox(height: 12),
              _MonthAgenda(
                  entries: entries,
                  key: ValueKey((house.id, month.year, month.month))),
            ],
          ],
        ),
      ),
    );
  }

  static const _homeModes = [
    EntryMode.income,
    EntryMode.fixedExpense,
    EntryMode.cardInvoice,
    EntryMode.goalContribution,
  ];

  String _entryMode(Entry entry) {
    if ((entry.mode ?? '').isNotEmpty) return entry.mode!;

    EntryGroup? group;
    for (final item in groups) {
      if (item.id == entry.groupId) {
        group = item;
        break;
      }
    }

    final name = group?.name.toLowerCase() ?? '';

    if (name.contains('entrada') || name.contains('receita'))
      return EntryMode.income;
    if (name.contains('cart')) return EntryMode.cardInvoice;
    if (name.contains('moto') ||
        name.contains('carro') ||
        name.contains('financi')) return EntryMode.financing;
    if (name.contains('porquinho') || name.contains('meta'))
      return EntryMode.goalContribution;
    if (name.contains('terce') || name.contains('outro'))
      return EntryMode.thirdParty;
    return EntryMode.fixedExpense;
  }
}

class _PaymentProgress extends StatelessWidget {
  final double total;
  final double paid;
  final double remaining;
  final double realizedBalance;

  const _PaymentProgress({
    required this.total,
    required this.paid,
    required this.remaining,
    required this.realizedBalance,
  });

  @override
  Widget build(BuildContext context) {
    final progress =
        total > 0 ? (paid / total).clamp(0.0, 1.0).toDouble() : 0.0;
    final percent = (progress * 100).toStringAsFixed(1).replaceAll('.', ',');
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: OriaTheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Progresso dos pagamentos',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Text(total > 0 ? '$percent% pago' : 'Nenhuma despesa prevista',
              style: TextStyle(
                  color: OriaTheme.muted, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              color: OriaTheme.blue,
              backgroundColor: OriaTheme.surfaceAlt,
            ),
          ),
          const SizedBox(height: 14),
          Text('Falta pagar', style: TextStyle(color: OriaTheme.muted)),
          Text(money(remaining),
              style:
                  const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
          const Divider(height: 24),
          Text('Saldo realizado', style: TextStyle(color: OriaTheme.muted)),
          Text(money(realizedBalance),
              style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: realizedBalance < 0
                      ? OriaTheme.danger
                      : OriaTheme.success)),
        ],
      ),
    );
  }
}

class _HeroHeader extends StatelessWidget {
  final String houseName;
  final Future<void> Function() onRefresh;
  final VoidCallback? onSwitchHouse;

  const _HeroHeader({
    required this.houseName,
    required this.onRefresh,
    required this.onSwitchHouse,
  });

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Bom dia';
    if (hour < 18) return 'Boa tarde';
    return 'Boa noite';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [OriaTheme.heroStart, OriaTheme.heroEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: OriaTheme.heroShadow,
            blurRadius: 28,
            offset: Offset(0, 18),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const AppLogo(size: 54, showText: false),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_greeting()},',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Tooltip(
                            message: houseName,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => showDialog<void>(
                                context: context,
                                builder: (context) => AlertDialog(
                                  title: const Text('Casa atual'),
                                  content: SelectableText(houseName),
                                  actions: [
                                    TextButton(
                                      onPressed: () =>
                                          Navigator.of(context).pop(),
                                      child: const Text('Fechar'),
                                    ),
                                  ],
                                ),
                              ),
                              child: Text(
                                houseName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -0.6,
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (onSwitchHouse != null)
                          IconButton(
                            tooltip: 'Trocar de casa ou família',
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints.tightFor(
                              width: 44,
                              height: 44,
                            ),
                            onPressed: onSwitchHouse,
                            icon: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: Colors.white,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Sua casa, seu mês, seu controle.',
            style: TextStyle(
              color: Colors.white70,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ModeShortcutCard extends StatelessWidget {
  final String mode;
  final double total;
  final int count;
  final int paid;
  final VoidCallback onTap;
  final VoidCallback onAdd;

  const _ModeShortcutCard({
    required this.mode,
    required this.total,
    required this.count,
    required this.paid,
    required this.onTap,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: OriaTheme.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: OriaTheme.cardBorder),
          ),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: OriaTheme.surfaceAlt,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: OriaIcon(EntryMode.icon(mode), color: OriaTheme.blue),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _simpleModeLabel(mode),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$count itens • $paid pagos',
                      style: TextStyle(
                        color: OriaTheme.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      money(total),
                      style: TextStyle(
                        color: OriaTheme.blueDark,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    onPressed: onAdd,
                    tooltip: 'Novo lançamento em ${_simpleModeLabel(mode)}',
                    icon: const Icon(Icons.add_rounded),
                    style: IconButton.styleFrom(
                      backgroundColor: OriaTheme.surfaceAlt,
                      foregroundColor: OriaTheme.blue,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: OriaTheme.muted,
                    semanticLabel: 'Abrir ${_simpleModeLabel(mode)}',
                  ),
                ],
              ),
            ],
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
}

class _MonthAgenda extends StatefulWidget {
  const _MonthAgenda({super.key, required this.entries});
  final List<Entry> entries;

  @override
  State<_MonthAgenda> createState() => _MonthAgendaState();
}

class _MonthAgendaState extends State<_MonthAgenda> {
  bool _pendingOnly = true;
  int _limit = 4;
  void _filter(bool pending) => setState(() {
        _pendingOnly = pending;
        _limit = 4;
      });

  @override
  Widget build(BuildContext context) {
    if (widget.entries.isEmpty) return const _EmptyDashboard();
    final entries = widget.entries
        .where((e) =>
            !_pendingOnly || (e.isExpense && e.countsInPlanned && !e.isPaid))
        .toList()
      ..sort((a, b) {
        final da = a.dueDate;
        final db = b.dueDate;
        if (da == null && db != null) return 1;
        if (db == null && da != null) return -1;
        final dateOrder = da?.compareTo(db!) ?? 0;
        if (dateOrder != 0) return dateOrder;
        final titleOrder = a.title.compareTo(b.title);
        return titleOrder != 0 ? titleOrder : a.id.compareTo(b.id);
      });
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Agenda do mês',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, children: [
        ChoiceChip(
            label: const Text('A pagar'),
            selected: _pendingOnly,
            onSelected: (_) => _filter(true)),
        ChoiceChip(
            label: const Text('Todos'),
            selected: !_pendingOnly,
            onSelected: (_) => _filter(false)),
      ]),
      const SizedBox(height: 8),
      if (entries.isEmpty) const Text('Nenhuma despesa em aberto neste mês.'),
      for (final entry in entries.take(_limit))
        Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _RecentEntryTile(entry: entry)),
      if (entries.length > _limit)
        TextButton(
            onPressed: () => setState(() => _limit += 8),
            child: const Text('Mais lançamentos')),
    ]);
  }
}

class _RecentEntryTile extends StatelessWidget {
  final Entry entry;

  const _RecentEntryTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final statusColor = EntryStatus.color(entry.status);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: OriaTheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color:
                  entry.isIncome ? OriaTheme.successSoft : OriaTheme.dangerSoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: OriaIcon(
              entry.isIncome ? OriaGlyph.income : OriaGlyph.expense,
              color: entry.isIncome ? OriaTheme.success : OriaTheme.danger,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title,
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 4),
                Text(
                  dateLabel(entry.dueDate),
                  style: TextStyle(
                    color: OriaTheme.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                money(entry.amount),
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  entry.status == EntryStatus.partial
                      ? 'Parcial · valor total'
                      : EntryStatus.label(entry.status),
                  style: TextStyle(
                    color: statusColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  final String subtitle;

  const _SectionTitle({required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: TextStyle(
            color: OriaTheme.muted,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _ErrorBox extends StatelessWidget {
  final String message;

  const _ErrorBox({required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: OriaTheme.errorSurface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: OriaTheme.errorBorder),
        ),
        child: Text(
          message,
          style: TextStyle(
            color: OriaTheme.danger,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _EmptyDashboard extends StatelessWidget {
  const _EmptyDashboard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: OriaTheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Text(
        'Esse mês ainda está vazio. Use o botão + para lançar entradas, contas, cartões e porquinhos.',
        style: TextStyle(
          color: OriaTheme.muted,
          height: 1.4,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
