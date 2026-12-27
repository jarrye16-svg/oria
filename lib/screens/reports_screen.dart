import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../core/formatters.dart';
import '../core/status.dart';
import '../models/entry.dart';
import '../models/goal.dart';
import '../models/entry_group.dart';
import '../models/house.dart';
import '../services/entry_service.dart';
import '../widgets/oria_icon.dart';

class ReportsScreen extends StatefulWidget {
  final House house;
  final DateTime month;
  final List<EntryGroup> groups;
  final List<Goal> goals;
  final Future<void> Function(DateTime)? onShare;
  final Future<List<Entry>> Function(String, DateTime)? loadHistory;
  final ValueChanged<DateTime>? onMonthChanged;
  final VoidCallback? onAdd;
  final DateTime? highlightedMonth;
  final int refreshToken;

  const ReportsScreen({
    super.key,
    required this.house,
    required this.month,
    required this.groups,
    this.loadHistory,
    this.goals = const [],
    this.onShare,
    this.onMonthChanged,
    this.onAdd,
    this.highlightedMonth,
    this.refreshToken = 0,
  });

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  final _entryService = EntryService();

  late DateTime _selectedMonth;
  List<Entry> _allEntries = [];
  bool _loadingHistory = true;
  String? _historyError;
  int _request = 0;
  bool _sharing = false;

  Future<void> _share() async {
    final share = widget.onShare;
    if (share == null || _sharing) return;
    final month = _selectedMonth;
    setState(() => _sharing = true);
    try {
      await share(month);
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content:
                  Text('Raio-X destacado em Análise para os membros da casa.')),
        );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content:
                  Text('Não consegui compartilhar o Raio-X. Tente novamente.')),
        );
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _selectedMonth = monthStart(widget.month);
    _loadHistory();
  }

  @override
  void didUpdateWidget(ReportsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.house.id != widget.house.id ||
        oldWidget.month != widget.month ||
        oldWidget.refreshToken != widget.refreshToken) {
      _selectedMonth = monthStart(widget.month);
      _loadHistory();
    }
  }

  Future<void> _loadHistory() async {
    final request = ++_request;
    setState(() {
      _loadingHistory = true;
      _historyError = null;
    });

    try {
      final load = widget.loadHistory ?? _entryService.getReportEntries;
      final entries = await load(widget.house.id, _selectedMonth);
      if (!mounted || request != _request) return;

      setState(() {
        _allEntries = entries;
        _loadingHistory = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;

      setState(() {
        _allEntries = [];
        _loadingHistory = false;
        _historyError =
            'Não foi possível carregar os lançamentos deste período.';
      });
    }
  }

  List<Entry> get _sourceEntries => _allEntries;

  List<Entry> get _monthEntries {
    return _sourceEntries.where((entry) {
      final month = monthStart(entry.competenceMonth);
      return month.year == _selectedMonth.year &&
          month.month == _selectedMonth.month;
    }).toList();
  }

  double _sum(Iterable<Entry> entries, bool Function(Entry entry) test) {
    return entries.where(test).fold<double>(0, (s, e) => s + e.amount);
  }

  double _monthExpenses(DateTime month) {
    return _sum(
      _sourceEntries.where((e) {
        final entryMonth = monthStart(e.competenceMonth);
        return entryMonth.year == month.year && entryMonth.month == month.month;
      }),
      (e) => e.isExpense && e.countsInPlanned,
    );
  }

  double _monthIncome(DateTime month) {
    return _sum(
      _sourceEntries.where((e) {
        final entryMonth = monthStart(e.competenceMonth);
        return entryMonth.year == month.year && entryMonth.month == month.month;
      }),
      (e) => e.isIncome && e.countsInPlanned,
    );
  }

  void _changeMonth(int delta) {
    _selectMonth(DateTime(_selectedMonth.year, _selectedMonth.month + delta));
  }

  void _selectMonth(DateTime month) {
    if (_selectedMonth == month) return;
    if (widget.onMonthChanged case final onChanged?) {
      onChanged(month);
      return;
    }
    _selectedMonth = month;
    _loadHistory();
  }

  String _groupName(String? id) {
    if (id == null) return 'Sem categoria';
    for (final g in widget.groups) {
      if (g.id == id) return g.name;
    }
    return 'Sem categoria';
  }

  List<_ReportRow> _byCategory(List<Entry> entries) {
    final map = <String, double>{};
    for (final entry in entries.where(
      (e) => e.isExpense && e.countsInPlanned,
    )) {
      final key = _groupName(entry.groupId);
      map[key] = (map[key] ?? 0) + entry.amount;
    }
    return _rowsFromMap(map);
  }

  List<_ReportRow> _byCard(List<Entry> entries) {
    final map = <String, double>{};
    for (final entry in entries.where(
      (e) =>
          e.isExpense && e.mode == EntryMode.cardInvoice && e.countsInPlanned,
    )) {
      map[entry.title] = (map[entry.title] ?? 0) + entry.amount;
    }
    return _rowsFromMap(map);
  }

  List<_ReportRow> _topExpenses(List<Entry> entries) {
    final rows = entries
        .where((e) => e.isExpense && e.countsInPlanned)
        .map((e) => _ReportRow(e.title, e.amount))
        .toList();

    rows.sort((a, b) => b.value.compareTo(a.value));
    return rows.take(5).toList();
  }

  List<_ReportRow> _rowsFromMap(Map<String, double> map) {
    final rows = map.entries.map((e) => _ReportRow(e.key, e.value)).toList();
    rows.sort((a, b) => b.value.compareTo(a.value));
    return rows;
  }

  List<_MonthPoint> _historyPoints() {
    final points = <_MonthPoint>[];

    for (var index = 5; index >= 0; index--) {
      final month = DateTime(
        _selectedMonth.year,
        _selectedMonth.month - index,
        1,
      );
      final income = _monthIncome(month);
      final expense = _monthExpenses(month);

      points.add(
        _MonthPoint(
          month: month,
          income: income,
          expense: expense,
          current: month.year == _selectedMonth.year &&
              month.month == _selectedMonth.month,
        ),
      );
    }

    return points;
  }

  @override
  Widget build(BuildContext context) {
    final monthEntries = _monthEntries;
    final plannedIncome = _sum(
      monthEntries,
      (e) => e.isIncome && e.countsInPlanned,
    );
    final plannedExpense = _sum(
      monthEntries,
      (e) => e.isExpense && e.countsInPlanned,
    );
    final paidExpense = _sum(monthEntries, (e) => e.isExpense && e.isPaid);
    final pendingExpense = _sum(
      monthEntries,
      (e) => e.isExpense && e.countsInPlanned && !e.isPaid,
    );
    final forecast = plannedIncome - plannedExpense;
    final receivedIncome = _sum(monthEntries, (e) => e.isIncome && e.isPaid);
    final realBalance = receivedIncome - paidExpense;

    final ready = !_loadingHistory && _historyError == null;
    final hasMonthEntries = monthEntries.isNotEmpty;
    final history = ready ? _historyPoints() : const <_MonthPoint>[];

    return Scaffold(
      appBar: AppBar(
          automaticallyImplyLeading: widget.onMonthChanged == null,
          title:
              Text(widget.onMonthChanged == null ? 'Raio-X do mês' : 'Análise'),
          actions: [
            if (widget.onShare != null)
              IconButton(
                  onPressed: _sharing ? null : _share,
                  tooltip: 'Destacar o Raio-X para a casa',
                  icon: const Icon(Icons.push_pin_outlined)),
          ]),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadHistory,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 112),
            children: [
              _Header(
                month: _selectedMonth,
                forecast: ready && hasMonthEntries ? forecast : null,
                showForecast: !ready || hasMonthEntries,
                onPrevious: () => _changeMonth(-1),
                onNext: () => _changeMonth(1),
                onCurrent: () => _selectMonth(monthStart(DateTime.now())),
              ),
              if (widget.highlightedMonth case final highlight?) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: highlight == _selectedMonth
                        ? null
                        : () => _selectMonth(highlight),
                    icon: const Icon(Icons.push_pin_outlined),
                    label: Text('Raio-X destacado · ${monthLabel(highlight)}'),
                  ),
                ),
              ],
              if (_loadingHistory) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(),
              ],
              if (_historyError != null) ...[
                const SizedBox(height: 12),
                _NoticeCard(text: _historyError!),
                TextButton(
                    onPressed: _loadHistory,
                    child: const Text('Tentar novamente')),
              ],
              const SizedBox(height: 14),
              if (ready && !hasMonthEntries) ...[
                _EmptyAnalysis(onAdd: widget.onAdd),
                const SizedBox(height: 14),
              ],
              if (ready &&
                  (hasMonthEntries ||
                      history.any((point) =>
                          point.income > 0 || point.expense > 0))) ...[
                _MonthHistoryChart(points: history, onSelect: _selectMonth),
                const SizedBox(height: 14),
              ],
              if (ready && hasMonthEntries) ...[
                Text('Controle mensal',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                Text('Fechamento do mês',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                _MonthInvoiceCard(
                  month: _selectedMonth,
                  plannedIncome: plannedIncome,
                  plannedExpense: plannedExpense,
                  paidExpense: paidExpense,
                  pendingExpense: pendingExpense,
                  forecast: forecast,
                  realBalance: realBalance,
                ),
                const SizedBox(height: 14),
                Text('Raio-X do mês',
                    style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                _SummaryGrid(
                  cards: [
                    _ReportCard(
                      title: 'Entradas',
                      value: money(plannedIncome),
                      icon: Icons.trending_up_rounded,
                      good: true,
                    ),
                    _ReportCard(
                      title: 'Despesas',
                      value: money(plannedExpense),
                      icon: Icons.receipt_long_rounded,
                      danger: plannedExpense > plannedIncome,
                    ),
                    _ReportCard(
                      title: 'Pago',
                      value: money(paidExpense),
                      icon: Icons.verified_rounded,
                    ),
                    _ReportCard(
                      title: 'Pendente',
                      value: money(pendingExpense),
                      icon: Icons.schedule_rounded,
                      danger: pendingExpense > 0,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _Breakdown(
                  title: 'Maiores gastos',
                  rows: _topExpenses(monthEntries),
                ),
                const SizedBox(height: 16),
                _Breakdown(
                  title: 'Para onde foi o dinheiro',
                  rows: _byCategory(monthEntries),
                ),
                const SizedBox(height: 16),
                _Breakdown(title: 'Por cartão', rows: _byCard(monthEntries)),
                const SizedBox(height: 16),
                _Breakdown(
                    title: 'A vencer',
                    rows: monthEntries
                        .where((entry) =>
                            entry.isExpense &&
                            !entry.isPaid &&
                            entry.dueDate != null &&
                            !entry.dueDate!.isBefore(DateTime.now().copyWith(
                                hour: 0,
                                minute: 0,
                                second: 0,
                                millisecond: 0,
                                microsecond: 0)))
                        .map((entry) => _ReportRow(
                            '${entry.title} · ${dateLabel(entry.dueDate)}',
                            entry.amount))
                        .toList()),
                const SizedBox(height: 16),
                _Breakdown(
                    title: 'O que falta nas metas',
                    rows: widget.goals
                        .where((goal) =>
                            goal.isActive && goal.houseId == widget.house.id)
                        .map((goal) => _ReportRow(goal.name, goal.remaining))
                        .toList()),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyAnalysis extends StatelessWidget {
  final VoidCallback? onAdd;

  const _EmptyAnalysis({this.onAdd});

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OriaIcon(OriaGlyph.analysis, color: OriaTheme.blue, size: 28),
              const SizedBox(height: 12),
              Text('Este mês ainda não tem lançamentos',
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 6),
              Text(
                'Quando houver entradas ou despesas, você verá o fechamento e os gastos por categoria. Use as setas para consultar outro mês.',
                style: TextStyle(color: OriaTheme.muted),
              ),
              if (onAdd != null) ...[
                const SizedBox(height: 10),
                TextButton.icon(
                    onPressed: onAdd,
                    icon: const Icon(Icons.add),
                    label: const Text('Adicionar lançamento')),
              ],
            ],
          ),
        ),
      );
}

class _Header extends StatelessWidget {
  final DateTime month;
  final double? forecast;
  final bool showForecast;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final VoidCallback onCurrent;

  const _Header({
    required this.month,
    required this.forecast,
    required this.showForecast,
    required this.onPrevious,
    required this.onNext,
    required this.onCurrent,
  });

  @override
  Widget build(BuildContext context) {
    final positive = (forecast ?? 0) >= 0;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [OriaTheme.heroStart, OriaTheme.heroEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Mês anterior',
                onPressed: onPrevious,
                icon: const Icon(Icons.chevron_left_rounded),
                color: Colors.white,
                style: IconButton.styleFrom(backgroundColor: Colors.white24),
              ),
              Expanded(
                child: Text(
                  monthLabel(month),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 23,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Próximo mês',
                onPressed: onNext,
                icon: const Icon(Icons.chevron_right_rounded),
                color: Colors.white,
                style: IconButton.styleFrom(backgroundColor: Colors.white24),
              ),
            ],
          ),
          if (month != monthStart(DateTime.now()))
            Center(
                child: TextButton(
                    onPressed: onCurrent,
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    child: const Text('Este mês'))),
          if (showForecast) const SizedBox(height: 12),
          if (forecast != null)
            Text(
              forecast == 0
                  ? 'Entradas e despesas previstas têm o mesmo total.'
                  : positive
                      ? 'Mês previsto no positivo.'
                      : 'Atenção: mês previsto no negativo.',
              style: const TextStyle(
                color: Colors.white70,
                fontWeight: FontWeight.w700,
              ),
            ),
          if (showForecast) const SizedBox(height: 14),
          if (showForecast)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Previsão do mês',
                    style: TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    forecast == null ? '—' : money(forecast!),
                    style: TextStyle(
                      color: positive ? Colors.white : const Color(0xFFFFD1D1),
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MonthHistoryChart extends StatelessWidget {
  final List<_MonthPoint> points;
  final void Function(DateTime month) onSelect;

  const _MonthHistoryChart({required this.points, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final maxValue = points.fold<double>(0, (max, point) {
      final pointMax =
          point.expense > point.income ? point.expense : point.income;
      return pointMax > max ? pointMax : max;
    });

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      decoration: BoxDecoration(
        color: OriaTheme.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Planejamento em seis meses',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text(
            'Entradas e despesas previstas. Toque em um mês para ver os valores.',
            style: TextStyle(
              color: OriaTheme.muted,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 14),
          if (maxValue <= 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Ainda não há lançamentos nesses meses.',
                style: TextStyle(color: OriaTheme.muted, fontSize: 12),
              ),
            ),
          SizedBox(
            height: 172 + MediaQuery.textScalerOf(context).scale(14) * 2,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: points.map((point) {
                final incomePct = maxValue <= 0
                    ? 0.0
                    : (point.income / maxValue).clamp(0.0, 1.0);
                final expensePct = maxValue <= 0
                    ? 0.0
                    : (point.expense / maxValue).clamp(0.0, 1.0);

                return Expanded(
                  child: Tooltip(
                    message:
                        '${monthLabel(point.month)} · Entradas ${money(point.income)} · Despesas ${money(point.expense)}',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => onSelect(point.month),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Semantics(
                          button: true,
                          selected: point.current,
                          excludeSemantics: true,
                          label:
                              '${monthLabel(point.month)}, entradas ${money(point.income)}, despesas ${money(point.expense)}',
                          child: _HistoryBar(
                              point: point,
                              incomePct: incomePct,
                              expensePct: expensePct),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _Legend(color: OriaTheme.success, label: 'Entradas'),
              SizedBox(width: 12),
              _Legend(color: OriaTheme.blue, label: 'Despesas'),
            ],
          ),
        ],
      ),
    );
  }
}

class _HistoryBar extends StatelessWidget {
  final _MonthPoint point;
  final double incomePct;
  final double expensePct;

  const _HistoryBar({
    required this.point,
    required this.incomePct,
    required this.expensePct,
  });

  @override
  Widget build(BuildContext context) {
    final incomeHeight = 121 * incomePct;
    final expenseHeight = 121 * expensePct;

    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        SizedBox(
          height: 130,
          child: Stack(
            alignment: Alignment.bottomCenter,
            children: [
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(height: 1, color: OriaTheme.cardBorder),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    width: 12,
                    height: incomeHeight,
                    decoration: BoxDecoration(
                      color: OriaTheme.success,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Container(
                    width: 12,
                    height: expenseHeight,
                    decoration: BoxDecoration(
                      color: OriaTheme.blue,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        if (point.current)
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(
              color: OriaTheme.text,
              shape: BoxShape.circle,
            ),
          )
        else
          const SizedBox(height: 9),
        const SizedBox(height: 4),
        Text(
          _shortMonthYearLabel(point.month),
          style: TextStyle(
            color: point.current ? OriaTheme.text : OriaTheme.muted,
            fontWeight: FontWeight.w900,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}

class _MonthInvoiceCard extends StatelessWidget {
  final DateTime month;
  final double plannedIncome;
  final double plannedExpense;
  final double paidExpense;
  final double pendingExpense;
  final double forecast;
  final double realBalance;

  const _MonthInvoiceCard({
    required this.month,
    required this.plannedIncome,
    required this.plannedExpense,
    required this.paidExpense,
    required this.pendingExpense,
    required this.forecast,
    required this.realBalance,
  });

  @override
  Widget build(BuildContext context) {
    final positive = forecast >= 0;
    final progress = plannedExpense > 0
        ? (paidExpense / plannedExpense).clamp(0.0, 1.0).toDouble()
        : 0.0;
    final percent = (progress * 100).toStringAsFixed(1).replaceAll('.', ',');

    return Container(
      decoration: BoxDecoration(
        color: OriaTheme.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: OriaTheme.infoSurface,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    monthLabel(month),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: positive ? OriaTheme.success : OriaTheme.danger,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    forecast == 0
                        ? 'Equilibrado'
                        : (positive ? 'Positivo' : 'Negativo'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _InvoiceLine(
            label: 'Entradas previstas',
            value: money(plannedIncome),
          ),
          _InvoiceLine(
            label: 'Despesas previstas',
            value: money(plannedExpense),
          ),
          _InvoiceLine(label: 'Já pago', value: money(paidExpense)),
          _InvoiceLine(label: 'Falta pagar', value: money(pendingExpense)),
          if (plannedExpense > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$percent% pago',
                      style: TextStyle(color: OriaTheme.muted)),
                  const SizedBox(height: 6),
                  LinearProgressIndicator(
                      value: progress,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(8),
                      color: OriaTheme.blue,
                      backgroundColor: OriaTheme.surfaceAlt),
                ],
              ),
            ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Saldo previsto',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                ),
                Text(
                  money(forecast),
                  style: TextStyle(
                    color: positive ? OriaTheme.success : OriaTheme.danger,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: OriaTheme.surfaceAlt,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Text(
              'Saldo real considerando apenas o que já foi pago: ${money(realBalance)}',
              style: TextStyle(
                color: OriaTheme.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InvoiceLine extends StatelessWidget {
  final String label;
  final String value;

  const _InvoiceLine({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: OriaTheme.muted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }
}

class _SummaryGrid extends StatelessWidget {
  final List<_ReportCard> cards;

  const _SummaryGrid({required this.cards});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (_, constraints) {
        final wide = constraints.maxWidth > 720;
        return GridView.count(
          crossAxisCount: wide ? 4 : 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.18,
          children: cards,
        );
      },
    );
  }
}

class _ReportCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final bool good;
  final bool danger;

  const _ReportCard({
    required this.title,
    required this.value,
    required this.icon,
    this.good = false,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = danger
        ? OriaTheme.danger
        : (good ? OriaTheme.success : OriaTheme.blueDark);

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: OriaTheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const Spacer(),
          Text(
            title,
            style: TextStyle(
              color: OriaTheme.muted,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                color: color,
                fontSize: 22,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Breakdown extends StatelessWidget {
  final String title;
  final List<_ReportRow> rows;

  const _Breakdown({required this.title, required this.rows});

  @override
  Widget build(BuildContext context) {
    final total = rows.fold<double>(0, (s, r) => s + r.value);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: OriaTheme.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 12),
          if (rows.isEmpty)
            Text(
              'Nada para mostrar neste mês.',
              style: TextStyle(
                color: OriaTheme.muted,
                fontWeight: FontWeight.w600,
              ),
            )
          else
            ...rows.map((row) {
              final pct = total <= 0 ? 0.0 : row.value / total;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            row.label,
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        Text(
                          money(row.value),
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: OriaTheme.blueDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: pct,
                        minHeight: 8,
                        backgroundColor: OriaTheme.surfaceAlt,
                        color: OriaTheme.blue,
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  final String text;

  const _NoticeCard({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: OriaTheme.warnSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: OriaTheme.warnBorder),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: OriaTheme.warnText,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  final Color color;
  final String label;

  const _Legend({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(
            color: OriaTheme.muted,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _MonthPoint {
  final DateTime month;
  final double income;
  final double expense;
  final bool current;

  const _MonthPoint({
    required this.month,
    required this.income,
    required this.expense,
    required this.current,
  });
}

class _ReportRow {
  final String label;
  final double value;

  const _ReportRow(this.label, this.value);
}

String _shortMonthYearLabel(DateTime month) {
  const names = [
    'jan',
    'fev',
    'mar',
    'abr',
    'mai',
    'jun',
    'jul',
    'ago',
    'set',
    'out',
    'nov',
    'dez',
  ];

  final name = names[month.month - 1];
  final year = (month.year % 100).toString().padLeft(2, '0');
  return '$name/$year';
}
