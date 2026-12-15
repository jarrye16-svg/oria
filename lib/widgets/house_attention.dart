import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/formatters.dart';
import '../core/household_watch.dart';
import '../core/house_assistant.dart';
import '../models/entry.dart';
import '../models/entry_group.dart';
import '../models/goal.dart';
import '../models/invoice_overview.dart';
import '../models/oria_card.dart';
import '../services/push_notification_service.dart';

enum HomeAlert {
  bills('Contas de hoje e amanhã'),
  statement('Fechamento e vencimento de fatura'),
  cardLimit('Fatura próxima do limite'),
  pattern('Gastos fora do padrão'),
  weekly('Resumo de domingo');

  const HomeAlert(this.label);
  final String label;
}

class HouseAttention extends StatefulWidget {
  final String houseId, userId;
  final DateTime month;
  final List<Entry> entries, history;
  final List<EntryGroup> groups;
  final List<OriaCardModel> cards;
  final List<Goal> goals;
  final void Function(Entry) onPay, onEntry;
  final void Function(Entry)? onSetDueDate;
  final void Function(OriaCardModel, DateTime) onInvoice;
  final VoidCallback onGoals, onReports;
  final bool loading, incomplete;

  const HouseAttention({
    super.key,
    required this.houseId,
    required this.userId,
    required this.month,
    required this.entries,
    required this.history,
    required this.groups,
    required this.cards,
    required this.goals,
    required this.onPay,
    required this.onEntry,
    this.onSetDueDate,
    required this.onInvoice,
    required this.onGoals,
    required this.onReports,
    this.loading = false,
    this.incomplete = false,
  });

  @override
  State<HouseAttention> createState() => _HouseAttentionState();
}

class _HouseAttentionState extends State<HouseAttention> {
  Set<HomeAlert> _enabled = {};
  bool _ready = false;
  bool _expanded = false;
  final _push = PushNotificationService();
  Set<String> _pushTypes = {};
  bool _pushReady = false;
  bool _saving = false;

  String _preference(HomeAlert type) =>
      'oria.home.alert.${widget.userId}.${widget.houseId}.${type.name}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _enabled = HomeAlert.values
          .where((type) =>
              (prefs.getBool(_preference(type)) ?? (type != HomeAlert.weekly)))
          .toSet();
      _ready = true;
    });
    if (PushNotificationService.attentionSupported && _push.isSupported) {
      try {
        final types =
            await _push.getAttentionTypes(widget.houseId, widget.userId);
        await _push.prepare();
        if (mounted)
          setState(() {
            _pushTypes = types;
            _pushReady = true;
          });
      } catch (_) {
        // Local attention remains available while push is unavailable.
      }
    }
  }

  Future<void> _configure() async {
    if (_saving) return;
    final selected = Set<HomeAlert>.of(_enabled);
    var sendPush = _pushTypes.isNotEmpty;
    final apply = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, redraw) => AlertDialog(
          scrollable: true,
          title: const Text('Alertas do Vinci'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                  'Escolha os alertas que deseja ver no Vinci neste aparelho. Pendências e saldo continuam disponíveis na visão do mês.'),
              if (_pushReady)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Enviar também como notificação'),
                  subtitle: const Text(
                      'Os tipos abaixo serão enviados aos aparelhos autorizados. Os valores ficam no Ovinci.'),
                  value: sendPush,
                  onChanged: (value) => redraw(() => sendPush = value),
                ),
              for (final type in HomeAlert.values)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(type.label),
                  value: selected.contains(type),
                  onChanged: (value) => redraw(() {
                    if (value) {
                      selected.add(type);
                    } else {
                      selected.remove(type);
                    }
                  }),
                ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Salvar')),
          ],
        ),
      ),
    );
    if (!mounted || apply != true) return;
    setState(() => _saving = true);
    try {
      if (_pushReady) {
        final requested =
            sendPush ? selected.map((type) => type.name).toSet() : <String>{};
        if (requested.isNotEmpty && _pushTypes.isEmpty)
          await _push.enableForThisDevice();
        await _push.setAttentionTypes(widget.houseId, widget.userId, requested);
        if (mounted) setState(() => _pushTypes = requested);
      }
      final prefs = await SharedPreferences.getInstance();
      for (final type in HomeAlert.values) {
        await prefs.setBool(_preference(type), selected.contains(type));
      }
      if (mounted) setState(() => _enabled = selected);
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'Não consegui salvar os alertas. Confira a permissão de notificações ou tente novamente.')),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _line(IconData icon, String title, String details, VoidCallback action,
          [String actionLabel = 'Ver']) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(details),
        trailing: TextButton(onPressed: action, child: Text(actionLabel)),
      );

  @override
  Widget build(BuildContext context) {
    // Datas do banco são dias civis. UTC evita horas a menos nas mudanças de fuso.
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    int daysLeft(DateTime date) =>
        DateTime.utc(date.year, date.month, date.day).difference(today).inDays;
    final all = <String, Entry>{
      for (final entry in [...widget.history, ...widget.entries])
        if (entry.houseId == widget.houseId) entry.id: entry,
    }.values.toList();
    final current =
        widget.entries.where((entry) => entry.houseId == widget.houseId);
    final watch = HouseholdWatch.fromEntries(widget.houseId, widget.month, all);
    final forecast = projectedBalance(current);
    final alertRows = <Widget>[];
    final due = all.where((entry) {
      final date = entry.dueDate;
      return entry.isExpense &&
          entry.cardId == null &&
          !entry.isPaid &&
          entry.countsInPlanned &&
          date != null &&
          (daysLeft(date) < 0 ||
              (_enabled.contains(HomeAlert.bills) && daysLeft(date) <= 1));
    }).toList()
      ..sort((a, b) => a.dueDate!.compareTo(b.dueDate!));
    for (final entry in due) {
      final days = daysLeft(entry.dueDate!);
      final label = days < 0
          ? 'Atrasada desde ${dateLabel(entry.dueDate)}'
          : days == 0
              ? 'Vence hoje'
              : 'Vence amanhã';
      alertRows.add(_line(
          Icons.event_available_rounded,
          entry.title,
          '$label · ${money(entry.amount)}',
          () => widget.onPay(entry),
          'Pagar'));
    }
    for (final entry in current.where((entry) =>
        entry.isExpense &&
        entry.cardId == null &&
        !entry.isPaid &&
        entry.countsInPlanned &&
        entry.dueDate == null)) {
      alertRows.add(_line(
          Icons.event_busy_outlined,
          entry.title,
          'Sem vencimento · ${money(entry.amount)}',
          () => (widget.onSetDueDate ?? widget.onEntry)(entry),
          'Definir data'));
    }
    for (final card in widget.cards
        .where((card) => card.houseId == widget.houseId && card.isActive)) {
      for (final month in [monthStart(now), nextMonth(now)]) {
        final invoice = InvoiceOverview(card, month, all);
        if (_enabled.contains(HomeAlert.statement)) {
          final closing = invoice.closing;
          final due = invoice.due;
          if (closing != null &&
              daysLeft(closing) >= 0 &&
              daysLeft(closing) <= 2) {
            alertRows.add(_line(
                Icons.credit_card_rounded,
                card.name,
                'Fatura fecha em ${dateLabel(closing)}',
                () => widget.onInvoice(card, month)));
          }
          if (!invoice.settled &&
              invoice.count > 0 &&
              due != null &&
              daysLeft(due) <= 1) {
            alertRows.add(_line(
                Icons.receipt_long_rounded,
                card.name,
                'Vencimento da fatura: ${dateLabel(due)}',
                () => widget.onInvoice(card, month)));
          }
        }
        final limit = card.limitAmount;
        if (_enabled.contains(HomeAlert.cardLimit) &&
            limit != null &&
            limit > 0 &&
            !invoice.settled &&
            invoice.totalCents / 100 >= limit * .8) {
          alertRows.add(_line(
              Icons.credit_card_rounded,
              card.name,
              'Fatura de ${monthLabel(month)} em pelo menos 80% do limite cadastrado.',
              () => widget.onInvoice(card, month)));
        }
      }
    }
    for (final goal in widget.goals.where((goal) =>
        goal.houseId == widget.houseId &&
        goal.isActive &&
        goal.progress >= .8 &&
        goal.progress < 1)) {
      alertRows.add(_line(
          Icons.flag_rounded,
          goal.name,
          'Faltam ${money(goal.remaining)} para alcançar a meta.',
          widget.onGoals));
    }
    if (_enabled.contains(HomeAlert.pattern)) {
      for (final group
          in widget.groups.where((group) => group.houseId == widget.houseId)) {
        final typical = watch.categoriesAbovePattern[group.id];
        if (typical == null) continue;
        alertRows.add(_line(
            Icons.insights_rounded,
            group.name,
            'Acima da média dos meses anteriores (${money(typical)}).',
            widget.onReports));
      }
      for (final entry in watch.unusual) {
        alertRows.add(_line(
            Icons.search_rounded,
            entry.title,
            '${money(entry.amount)} acima do valor habitual. Confira a cobrança.',
            () => widget.onEntry(entry)));
      }
    }
    if (_enabled.contains(HomeAlert.weekly) && now.weekday == DateTime.sunday) {
      alertRows.add(_line(Icons.calendar_view_week_rounded, 'Resumo de domingo',
          'Confira os pagamentos e a previsão da casa.', widget.onReports));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                      child: Text('Precisa de atenção',
                          style: Theme.of(context).textTheme.titleMedium)),
                  IconButton(
                    tooltip: 'Configurar alertas do Vinci',
                    icon: const Icon(Icons.notifications_none),
                    onPressed: _ready && !_saving ? _configure : null,
                  ),
                ]),
                if (widget.loading)
                  const Text('Conferindo faturas, metas e histórico…')
                else if (widget.incomplete)
                  const Text(
                      'Parte dos dados não carregou. Puxe para atualizar.')
                else if (alertRows.isEmpty)
                  const Text(
                      'Nenhum alerta por aqui. Veja o que já entrou e o que ainda falta pagar no Raio-X.'),
                ...(_expanded ? alertRows : alertRows.take(3)),
                if (alertRows.length > 3)
                  TextButton(
                    onPressed: () => setState(() => _expanded = !_expanded),
                    child: Text(_expanded
                        ? 'Ver menos'
                        : 'Ver todos (${alertRows.length})'),
                  ),
                _line(
                    Icons.account_balance_wallet_outlined,
                    'Saldo após pagar tudo',
                    current.isEmpty
                        ? 'Adicione uma receita e uma despesa para projetar o mês.'
                        : '${money(forecast)} · ${monthLabel(widget.month)}',
                    widget.onReports),
              ],
            ),
          ),
        ),
        if (watch.subscriptions.isNotEmpty ||
            watch.recurringBills.isNotEmpty ||
            watch.installments.isNotEmpty)
          Card(
            child: ExpansionTile(
              leading: const Icon(Icons.visibility_outlined),
              title: const Text('Vigia da casa'),
              subtitle: Text(
                  '${money(watch.subscriptionTotal)} / mês em possíveis assinaturas'),
              children: [
                const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    child: Text(
                        'O Vigia observa cobranças recorrentes e mudanças nos seus lançamentos. Confira se você ainda usa o que paga todo mês.')),
                for (final entry in watch.subscriptions)
                  _line(
                      Icons.repeat_rounded,
                      entry.title,
                      '${money(entry.amount)} · Vale revisar se ainda usa',
                      () => widget.onEntry(entry)),
                for (final entry in watch.recurringBills)
                  _line(
                      Icons.receipt_long_outlined,
                      entry.title,
                      '${money(entry.amount)} · Conta recorrente',
                      () => widget.onEntry(entry)),
                for (final entry in watch.installments)
                  _line(
                      Icons.format_list_numbered_rounded,
                      entry.title,
                      '${money(entry.amount)} · Parcela',
                      () => widget.onEntry(entry)),
              ],
            ),
          ),
      ],
    );
  }
}
