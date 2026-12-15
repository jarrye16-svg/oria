import '../widgets/oria_icon.dart';
import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/status.dart';
import '../core/friendly_error.dart';
import '../models/goal.dart';
import '../models/oria_card.dart';
import '../services/auth_service.dart';
import '../services/card_service.dart';
import '../widgets/house_attention.dart';
import 'card_invoice_detail_screen.dart';
import '../core/house_assistant.dart';
import 'reports_screen.dart';
import 'vinci_screen.dart';
import '../core/quick_entry.dart';
import '../core/request_id.dart';
import '../core/vinci_language.dart';
import '../models/card_billing_cycle.dart';
import '../models/entry.dart';
import '../models/entry_group.dart';
import '../models/house.dart';
import '../models/house_access.dart';
import '../services/entry_service.dart';
import '../services/goal_service.dart';
import '../services/member_service.dart';
import '../services/house_access_service.dart';
import 'cards_screen.dart';
import 'dashboard_screen.dart';
import 'entry_form_screen.dart';
import 'goals_screen.dart';
import 'mode_entries_screen.dart';
import 'month_screen.dart';
import 'expense_entries_screen.dart';
import 'settings_screen.dart';
import 'plans_screen.dart';
import '../widgets/scroll_aware_fab.dart';
import '../widgets/shell_navigation.dart';
import '../widgets/vinci_mascot.dart';

class ShellScreen extends StatefulWidget {
  final House house;
  final VoidCallback? onSwitchHouse;
  final Future<void> Function()? onFamilyChanged;
  final bool vinciEnabled;

  const ShellScreen({
    super.key,
    required this.house,
    this.onSwitchHouse,
    this.onFamilyChanged,
    this.vinciEnabled = const bool.fromEnvironment('ORIA_ENABLE_VINCI'),
  });

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> with WidgetsBindingObserver {
  final _entryService = EntryService();
  final _goalService = GoalService();
  late final _accessService = HouseAccessService();

  static const _analysisTab = 4;
  static const _cardsTab = 2;
  static const _goalsTab = 3;
  static const _settingsTab = 5;
  int _index = 0;
  final _vinciConversation = <VinciMessage>[];
  final _vinciData = ValueNotifier(0);
  bool _vinciGoalMilestone = false;
  bool _vinciOpen = false;
  DateTime _month = monthStart(DateTime.now());
  bool _loading = true;
  List<EntryGroup> _groups = [];
  List<Entry> _entries = [];
  List<Entry> _assistantHistory = [];
  DateTime? _sharedReportMonth;
  bool _attentionLoading = true;
  bool _attentionIncomplete = false;
  List<OriaCardModel> _attentionCards = [];
  List<Goal> _attentionGoals = [];
  final Set<String> _paying = {};
  double _goalContributions = 0;
  String? _error;
  int _loadRequest = 0;
  String? _autoPreparedMonth;
  HouseAccess? _access;
  bool _trialBannerDismissed = false;
  bool _lastDayNoticeShown = false;

  /// Abas já abertas ficam guardadas (antes cada troca recriava a tela e
  /// buscava tudo de novo, com a tela vazia nesse meio tempo).
  final Set<int> _visitedTabs = {0};
  final Map<int, int> _tabTokens = {};

  /// Último resultado de cada mês já aberto: ao voltar a ele, os dados
  /// aparecem na hora (com a barra de atualização) enquanto chegam os novos.
  final Map<String, _MonthData> _monthCache = {};

  final _fab = FabScrollController();
  final _cardsScreenKey = GlobalKey<CardsScreenState>();
  final _goalsScreenKey = GlobalKey<GoalsScreenState>();

  String _monthKey(DateTime month) => '${month.year}-${month.month}';

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vinciData.dispose();
    _fab.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadAccess();
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadAccess();
  }

  Future<void> _loadAccess() async {
    try {
      final access = await _accessService.load(widget.house.id);
      if (!mounted) return;
      setState(() => _access = access);
      if (access.canWrite) _prepareCurrentMonthAutomatically();
      if (access.status == HouseAccessStatus.inTrial &&
          access.trialDaysRemaining == 1 &&
          !_lastDayNoticeShown) {
        _lastDayNoticeShown = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _showLastTrialDay(access);
        });
      }
    } catch (_) {
      // A validade final é sempre aplicada pelo RLS do servidor.
    }
  }

  Future<void> _prepareCurrentMonthAutomatically() async {
    final now = DateTime.now();
    final month = monthStart(now);
    final key = _monthKey(month);
    if (_autoPreparedMonth == key) return;
    try {
      await _entryService.generateNextMonth(
        houseId: widget.house.id,
        currentMonth: month,
      );
      _autoPreparedMonth = key;
    } catch (_) {
      // A regra de escrita é validada no servidor. Tenta novamente ao retomar.
    }
  }

  Future<void> _showLastTrialDay(HouseAccess access) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Seu teste termina hoje'),
        content: const Text(
          'Seus dados continuarão disponíveis para consulta. Veja os planos para manter a criação e edição liberadas.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Agora não'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(context).pop();
              _openPlans(access);
            },
            child: const Text('Ver planos'),
          ),
        ],
      ),
    );
  }

  void _openPlans([HouseAccess? access]) {
    final state = access ?? _access;
    if (state == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => PlansScreen(access: state)),
    );
  }

  bool _requireWriteAccess() {
    final access = _access;
    if (access == null || access.canWrite) return true;
    _openPlans(access);
    return false;
  }

  Future<void> _load() async {
    if (!mounted) return;
    final request = ++_loadRequest;
    final month = _month;
    _loadAttention(request, month);
    setState(() {
      _loading = true;
      _attentionLoading = true;
      _attentionIncomplete = false;
      _error = null;
    });

    try {
      final results = await Future.wait<Object>([
        _entryService.getGroups(widget.house.id),
        _entryService.getEntries(houseId: widget.house.id, month: month),
        _goalService.getMonthContributions(
          houseId: widget.house.id,
          month: month,
        ),
      ]);
      final groups = results[0] as List<EntryGroup>;
      final entries = results[1] as List<Entry>;
      final goalContributions = results[2] as double;

      if (!mounted || request != _loadRequest) return;

      _monthCache[_monthKey(month)] = _MonthData(entries, goalContributions);
      setState(() {
        _groups = groups;
        _entries = entries;
        _goalContributions = goalContributions;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || request != _loadRequest) return;

      setState(() {
        _loading = false;
        _error = 'Não consegui carregar os dados agora.';
      });
    } finally {
      if (mounted && request == _loadRequest) _vinciData.value++;
    }
  }

  void _changeMonth(int delta) =>
      _setMonth(DateTime(_month.year, _month.month + delta, 1));

  void _setMonth(DateTime month) {
    final period = monthStart(month);
    if (_month == period) return;
    setState(() {
      _month = period;
      final cached = _monthCache[_monthKey(_month)];
      _entries = cached?.entries ?? [];
      _goalContributions = cached?.goalContributions ?? 0;
    });
    _load();
  }

  Future<void> _loadAttention(int request, DateTime month) async {
    final houseId = widget.house.id;
    final now = monthStart(DateTime.now());
    final lastMonth = month.isAfter(now) ? month : nextMonth(now);
    var incomplete = false;
    await Future.wait([
      if (EntryService.assistantBackendEnabled)
        () async {
          final shared = await _entryService.getSharedReportMonth(houseId);
          if (mounted && request == _loadRequest)
            setState(() => _sharedReportMonth = shared);
        }(),
      if (widget.vinciEnabled)
        () async {
          final cards = await CardService().getCards(houseId);
          if (mounted && request == _loadRequest)
            setState(() => _attentionCards = cards);
        }(),
      () async {
        final goals = await _goalService.getGoals(houseId);
        if (mounted && request == _loadRequest) {
          final previous = {
            for (final goal in _attentionGoals) goal.id: goal.progress
          };
          setState(() {
            _vinciGoalMilestone = _vinciGoalMilestone ||
                widget.vinciEnabled &&
                    goals.any((goal) =>
                        goal.houseId == houseId &&
                        goal.isActive &&
                        goal.progress >= 1 &&
                        (previous[goal.id] ?? 1) < 1);
            _attentionGoals = goals;
          });
        }
      }(),
      () async {
        final history =
            await _entryService.getReportEntries(houseId, lastMonth);
        if (mounted && request == _loadRequest)
          setState(() => _assistantHistory = history);
      }(),
      if (widget.vinciEnabled)
        () async {
          final rows =
              await _entryService.getOverdueCandidates(houseId, DateTime.now());
          if (mounted && request == _loadRequest) {
            setState(() => _overdueCandidates = rows);
          }
        }(),
    ].map((future) => future.catchError((Object _) {
          incomplete = true;
        })));
    if (mounted && request == _loadRequest) {
      setState(() {
        _attentionLoading = false;
        _attentionIncomplete = incomplete;
      });
      _vinciData.value++;
    }
  }

  Future<void> _payFromAttention(Entry entry) async {
    if (!_requireWriteAccess() || !_paying.add(entry.id)) return;
    try {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Marcar como pago?'),
          content: Text('${entry.title} · ${money(entry.amount)}'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Confirmar pagamento')),
          ],
        ),
      );
      if (!mounted || confirm != true) return;
      await _entryService.setEntryPaid(entry, true);
      if (mounted) await _load();
    } catch (error) {
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(error))));
    } finally {
      _paying.remove(entry.id);
    }
  }

  Future<void> _openAttentionInvoice(OriaCardModel card, DateTime month) async {
    final entries = <String, Entry>{
      for (final entry in [..._assistantHistory, ..._entries])
        if (entry.houseId == widget.house.id &&
            entry.cardId == card.id &&
            monthStart(entry.competenceMonth) == monthStart(month))
          entry.id: entry,
    };
    await Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => CardInvoiceDetailScreen(
        card: card,
        month: month,
        entries: entries.values.toList(),
        onChanged: _load,
        onEditEntry: (entry) => _openEntryForm(entry: entry),
        onAddEntry: () => _openCardEntryForm(card.id, month: month),
      ),
    ));
    if (mounted) await _load();
  }

  void _goToTab(int value) => setState(() {
        if (_visitedTabs.contains(value) && value != _index) {
          _tabTokens[value] = (_tabTokens[value] ?? 0) + 1;
        }
        _visitedTabs.add(value);
        _index = value;
        _fab.show();
      });

  Future<void> _openEntryForm(
      {Entry? entry,
      String? initialMode,
      String? phrase,
      bool pickDueDateOnOpen = false}) async {
    if (!_requireWriteAccess()) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EntryFormScreen(
          house: widget.house,
          month: entry?.competenceMonth ?? _month,
          groups: _groups,
          entry: entry,
          initialMode: initialMode,
          initialPhrase: phrase,
          pickDueDateOnOpen: pickDueDateOnOpen,
          learningEntries: [..._entries, ..._assistantHistory],
        ),
      ),
    );

    if (saved == true) {
      await _load();
    }
  }

  void _openReports() => _goToTab(_analysisTab);

  bool get _vinciHasAttention => _vinciOverdue.isNotEmpty;

  List<Entry> _overdueCandidates = [];

  List<({Entry entry, DateTime due, OriaCardModel? card})> get _vinciOverdue {
    final today = DateUtils.dateOnly(DateTime.now());
    final cards = {for (final card in _attentionCards) card.id: card};
    final entries = {
      for (final entry in [
        ..._overdueCandidates,
        ..._assistantHistory,
        ..._entries
      ])
        if (entry.houseId == widget.house.id) entry.id: entry,
    };
    final overdue = <({Entry entry, DateTime due, OriaCardModel? card})>[];
    final invoices = <String, int>{};
    for (final entry in entries.values) {
      if (!entry.isExpense || entry.isPaid || !entry.countsInPlanned) continue;
      final card = cards[entry.cardId];
      var due = entry.dueDate;
      final day = card?.dueDay;
      if (due == null && day != null && day >= 1 && day <= 31) {
        final month = entry.competenceMonth;
        due = DateTime(month.year, month.month,
            day.clamp(1, DateUtils.getDaysInMonth(month.year, month.month)));
      }
      if (due == null || !DateUtils.dateOnly(due).isBefore(today)) continue;
      final row = (entry: entry, due: due, card: card);
      if (card == null) {
        overdue.add(row);
      } else {
        final key = '${card.id}-${_monthKey(entry.competenceMonth)}';
        final index = invoices[key];
        if (index == null) {
          invoices[key] = overdue.length;
          overdue.add(row);
        } else if (due.isBefore(overdue[index].due)) {
          overdue[index] = row;
        }
      }
    }
    return overdue..sort((a, b) => a.due.compareTo(b.due));
  }

  Widget _vinciAttention(BuildContext chatContext) {
    if (_error != null)
      return ListTile(
        title: const Text('Não foi possível carregar as pendências.'),
        trailing:
            TextButton(onPressed: _load, child: const Text('Tentar de novo')),
      );
    final overdue = _vinciOverdue;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (overdue.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Vencidos',
                  style: Theme.of(chatContext).textTheme.titleMedium),
              for (final row in overdue.take(5))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(row.card?.name ?? row.entry.title),
                  subtitle: Text('Vencido em ${dateLabel(row.due)}'),
                  trailing: TextButton(
                    onPressed: row.card == null
                        ? () => _payFromAttention(row.entry)
                        : () => _openAttentionInvoice(
                            row.card!, row.entry.competenceMonth),
                    child: Text(row.card == null ? 'Pagar' : 'Ver fatura'),
                  ),
                ),
              if (overdue.length > 5)
                TextButton(
                    onPressed: () {
                      Navigator.of(chatContext).pop();
                      _goToTab(1);
                    },
                    child: const Text('Ver todos em Mês')),
            ],
          ),
        ),
      HouseAttention(
        key: ValueKey((widget.house.id, AuthService().currentUser?.id)),
        houseId: widget.house.id,
        userId: AuthService().currentUser?.id ?? '',
        month: _month,
        entries: _entries,
        history: _assistantHistory,
        loading: _loading || _attentionLoading,
        incomplete: _attentionIncomplete,
        groups: _groups,
        cards: _attentionCards,
        goals: _attentionGoals,
        onPay: _payFromAttention,
        onEntry: (entry) => _openEntryForm(entry: entry),
        onSetDueDate: (entry) =>
            _openEntryForm(entry: entry, pickDueDateOnOpen: true),
        onInvoice: _openAttentionInvoice,
        onGoals: () {
          Navigator.of(chatContext).pop();
          _goToTab(3);
        },
        onReports: () {
          Navigator.of(chatContext).pop();
          _openReports();
        },
      ),
    ]);
  }

  Future<void> _openVinci({bool showOverdue = false}) async {
    if (_vinciOpen) return;
    _vinciOpen = true;
    final celebrateGoal = _vinciGoalMilestone;
    _vinciGoalMilestone = false;
    final period = _month;
    final hasDue = _entries.any((entry) =>
        entry.houseId == widget.house.id &&
        entry.isExpense &&
        entry.countsInPlanned &&
        !entry.isPaid &&
        entry.dueDate != null &&
        !entry.dueDate!.isAfter(DateTime.now().add(const Duration(days: 3))));
    final hasGoal = _attentionGoals.any((goal) =>
        goal.houseId == widget.house.id &&
        goal.isActive &&
        goal.progress >= .8 &&
        goal.progress < 1);
    final hasClosing = _attentionCards.any((card) =>
        card.houseId == widget.house.id &&
        card.isActive &&
        card.closingDay != null &&
        (card.closingDay! - DateTime.now().day).abs() <= 3);
    try {
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (chatContext) => VinciScreen(
          houseName: widget.house.name,
          month: period,
          conversation: _vinciConversation,
          hasAttention: _vinciHasAttention,
          openAttention: showOverdue,
          celebrateGoal: celebrateGoal,
          attention: ValueListenableBuilder<int>(
            valueListenable: _vinciData,
            builder: (_, __, ___) => _vinciAttention(chatContext),
          ),
          suggestions: [
            if (hasDue) 'O que falta vencer?' else 'Mercado 85 hoje',
            if (hasClosing)
              'Onde vejo as faturas?'
            else if (hasGoal)
              'Onde vejo minhas metas?'
            else
              'Quanto já foi pago?',
            'Qual o saldo previsto x realizado?',
            'Simular 600 em 3 parcelas',
            if (DateTime.now().day >= 26) 'Quanto gastamos no mês anterior?',
          ],
          onAsk: (phrase) => _askVinci(phrase, period),
          onReview: (context, phrase, draft) =>
              _reviewVinci(context, phrase, period, draft),
          onSave: _saveVinci,
          onUndo: (receipts) async {
            if (!_requireWriteAccess()) return 0;
            final count =
                await _entryService.undoVinciEntries(widget.house.id, receipts);
            if (mounted && count > 0) await _load();
            return count;
          },
          onNavigate: (tab, reportMonth) {
            Navigator.of(chatContext).pop();
            if (reportMonth != null) _setMonth(reportMonth);
            _goToTab(tab);
          },
        ),
      ));
    } finally {
      _vinciOpen = false;
    }
  }

  Future<List<EntryWriteReceipt>?> _reviewVinci(BuildContext context,
      String phrase, DateTime period, VinciDraft? draft) async {
    if (!_requireWriteAccess()) return null;
    List<EntryWriteReceipt> receipts = [];
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: .94,
        child: EntryFormScreen(
          house: widget.house,
          month: period,
          groups: _groups,
          initialPhrase: draft == null ? phrase : null,
          guidedDraft: draft?.entry,
          guidedGroupId: draft?.groupId,
          guidedDueDate: draft?.dueDate,
          guidedResponsible: draft?.responsible,
          learningEntries: [..._entries, ..._assistantHistory],
          onVinciSaved: (result) => receipts = result,
        ),
      ),
    );
    if (saved != true) return null;
    if (mounted) await _load();
    return receipts;
  }

  Future<VinciMessage> _askVinci(String phrase, DateTime period,
      {QuickEntry? parsed}) async {
    final text = normalizeCardOwner(phrase);
    final command = vinciCommand(phrase);
    if (command == VinciCommand.transfer) {
      final moneyText = RegExp(r'(?:r\$\s*)?\d[\d.,]*').firstMatch(text)?[0];
      if (moneyText != null) {
        return VinciMessage(
          'Entrou ou saiu?',
          choices: [
            (
              label: 'Entrou',
              select: (_) =>
                  _askVinci('recebi $moneyText de transferência', period)
            ),
            (
              label: 'Saiu',
              select: (_) =>
                  _askVinci('paguei $moneyText de transferência', period)
            ),
          ],
          onText: (answer) {
            final direction = normalizeCardOwner(answer);
            if (direction == 'entrou') {
              return _askVinci('recebi $moneyText de transferência', period);
            }
            if (direction == 'saiu') {
              return _askVinci('paguei $moneyText de transferência', period);
            }
            return Future.value();
          },
        );
      }
    }
    if (command != VinciCommand.other && command != VinciCommand.transfer) {
      return const VinciMessage('Não há um lançamento para essa ação agora.');
    }
    if (RegExp(
            r'\b(?:vigia|precisa de atencao|precisa da minha atencao|sem vencimento|assinaturas?|pendencias)\b')
        .hasMatch(text)) {
      return const VinciMessage(
          'Veja as contas, o saldo e as possíveis assinaturas em Atenção e Vigia.',
          showAttention: true);
    }
    if (RegExp(r'\b(?:apague|exclua|delete|remova|transfira)\b')
        .hasMatch(text)) {
      return const VinciMessage(
          'Nesta etapa, reviso novos lançamentos. Abra Mês para gerenciar os lançamentos existentes.',
          tab: 1);
    }
    if (text.startsWith('onde') || text.startsWith('como vejo')) {
      if (RegExp(r'\b(?:cart\w*|faturas?)\b').hasMatch(text)) {
        return const VinciMessage(
            'Abra Cartões e toque na fatura que quer consultar.',
            tab: 2);
      }
      if (RegExp(r'\bmetas?\b').hasMatch(text)) {
        return const VinciMessage(
            'Abra Metas para conferir os porquinhos da casa.',
            tab: 3);
      }
      if (RegExp(r'\b(?:categorias?|preferencias|configuracoes)\b')
          .hasMatch(text)) {
        return const VinciMessage(
            'As categorias e as preferências ficam em Ajustes.',
            tab: 5);
      }
      if (!text.contains('para onde foi') && !text.contains('dinheiro')) {
        return const VinciMessage(
            'Abra Análise para ver os gráficos e o fechamento do mês.',
            tab: _analysisTab);
      }
    }
    if (QuickEntry.describesInvoicePayment(phrase)) {
      return const VinciMessage(
          'Abra a fatura na aba Cartões para marcar o pagamento que já fez.',
          tab: 2);
    }
    if (text.contains('sem categoria') || text.contains('duplicado')) {
      final rows = (await _entryService.getEntries(
              houseId: widget.house.id, month: period))
          .where(
              (row) => row.houseId == widget.house.id && row.countsInPlanned);
      final groups = <(String, int, String, String?, DateTime?), List<Entry>>{};
      final missing = text.contains('sem categoria');
      var matches = <Entry>[];
      if (missing) {
        matches = rows.where((row) => row.groupId == null).toList();
      } else {
        for (final row in rows) {
          if (row.installmentSeriesId != null) continue;
          final key = (
            normalizeCardOwner(row.title),
            (row.amount * 100).round(),
            row.type,
            row.cardId,
            row.dueDate
          );
          (groups[key] ??= []).add(row);
        }
        matches = groups.values
            .where((group) => group.length > 1)
            .expand((group) => group)
            .toList();
      }
      return VinciMessage(
        '${matches.length} ${missing ? 'lançamento(s) sem categoria' : 'lançamento(s) possivelmente duplicado(s)'}.'
        '${matches.take(3).map((e) => '\n${money(e.amount)} · ${e.title}').join()}',
        tab: 1,
        period: period,
        source: '${widget.house.name} · ${monthLabel(period)}',
      );
    }
    if (isHouseQuestion(phrase) || text.contains('para onde foi')) {
      if (text.startsWith('fatura ')) {
        return const VinciMessage(
            'Escolha um cartão para ver a fatura e o vencimento.',
            tab: 2);
      }
      if (RegExp(r'\bmetas?\b').hasMatch(text)) {
        final goals = _attentionGoals
            .where((goal) => goal.houseId == widget.house.id && goal.isActive)
            .toList();
        if (goals.isNotEmpty) {
          return VinciMessage(
              goals
                  .take(3)
                  .map((g) => '${(g.progress * 100).round()}% · ${g.name}')
                  .join('\n'),
              tab: 3,
              source: '${widget.house.name} · ${monthLabel(period)}');
        }
        return const VinciMessage(
            'Ainda não encontrei metas ativas para mostrar.',
            tab: 3);
      }
      final houseId = widget.house.id;
      final rows =
          await _entryService.getEntries(houseId: houseId, month: period);
      if (text.contains('mes anterior') || text.contains('mes passado')) {
        rows.addAll(await _entryService.getEntries(
          houseId: houseId,
          month: DateTime(period.year, period.month - 1),
        ));
      }
      if (RegExp(r'\bvence\b.*\b(?:hoje|semana)\b').hasMatch(text)) {
        final today = DateTime.now();
        final thisMonth = monthStart(today);
        final weekEnd =
            DateTime(today.year, today.month, today.day + 7 - today.weekday);
        for (final needed in {thisMonth, monthStart(weekEnd)}) {
          if (needed != period)
            rows.addAll(await _entryService.getEntries(
                houseId: houseId, month: needed));
        }
      }
      final answer = answerHouseQuestion(
          question: phrase,
          houseId: houseId,
          month: period,
          entries: rows,
          groups: _groups);
      if (answer == null) {
        return const VinciMessage(
            'Posso consultar saldo, despesas pagas, vencimentos e gastos por categoria. Para simular, diga o valor e as parcelas, se houver.',
            unsure: true);
      }
      return VinciMessage(answer,
          source:
              '${widget.house.name} · ${monthLabel(period)} · Lançamentos registrados na casa',
          tab: 1,
          period: period);
    }
    if (RegExp(r'^(?:organizar|organize|preparar|prepara|prepare|acerto)\b')
        .hasMatch(text)) {
      return const VinciMessage(
          'Ainda não faço essa organização pela conversa. Você pode conferir os lançamentos em Mês.',
          tab: 1);
    }
    final draft = parsed ?? QuickEntry.parse(phrase, cards: _attentionCards);
    if (draft == null) {
      return VinciMessage(
          'Quanto foi? Digite o valor ou complete o lançamento.',
          reviewPhrase: phrase,
          needsAmount: true);
    }
    if (draft.title.trim().isEmpty ||
        const {'negocio', 'coisa', 'algo'}
            .contains(normalizeCardOwner(draft.title))) {
      return VinciMessage('${money(draft.amount)}. Do que foi?',
          reviewPhrase: phrase, unsure: true, onText: (name) async {
        if (isHouseQuestion(name) || RegExp(r'\d').hasMatch(name)) return null;
        return _askVinci('$name ${draft.amount.toStringAsFixed(2)}', period,
            parsed: draft.guided(title: name));
      });
    }
    final cards = _attentionCards
        .where((card) => card.houseId == widget.house.id && card.isActive)
        .toList();
    final kind = draft.isIncome ? EntryType.income : EntryType.expense;
    final title = normalizeCardOwner(draft.title);
    final matching = {
      for (final entry in [..._assistantHistory, ..._entries])
        if (entry.houseId == widget.house.id &&
            entry.isIncome == draft.isIncome &&
            entry.countsInPlanned &&
            normalizeCardOwner(entry.title) == title)
          entry.id: entry,
    }.values.toList()
      ..sort((a, b) => (b.updatedAt ?? b.competenceMonth)
          .compareTo(a.updatedAt ?? a.competenceMonth));
    final knownGroup = matching
        .map((entry) => entry.groupId)
        .nonNulls
        .where((id) => _groups.any((group) =>
            group.houseId == widget.house.id &&
            group.kind == kind &&
            group.id == id))
        .firstOrNull;
    final namedCard = draft.matchingCardIds.length == 1
        ? cards
            .where((card) => draft.matchingCardIds.contains(card.id))
            .firstOrNull
        : null;
    final previousCard = matching
        .map((entry) => entry.cardId)
        .nonNulls
        .where((id) => cards.any((card) => card.id == id))
        .firstOrNull;
    final learnedCard = !draft.unnamedCatalogCard &&
            draft.matchingCardIds.isEmpty &&
            draft.payment != QuickPayment.immediate &&
            !RegExp(r'\b(?:boleto|conta de)\b').hasMatch(text)
        ? previousCard
        : null;
    final guide = _VinciGuide(phrase, draft, period, cards)
      ..cardId = namedCard?.id ?? learnedCard
      ..groupId = knownGroup
      ..responsible = matching.firstOrNull?.responsible
      ..payment = learnedCard == null ? draft.payment : QuickPayment.credit
      ..recurring =
          draft.recurring || (matching.firstOrNull?.isRecurring ?? false)
      ..split = draft.splitEqually ||
          (matching.firstOrNull?.notes?.contains('Divisão combinada: metade') ??
              false);
    final shortTitle = RegExp(r'^[\p{L}]+(?: [\p{L}]+)?$', unicode: true)
        .hasMatch(draft.title);
    final suggestion = draft.isIncome
        ? null
        : draft.category ??
            (shortTitle && title.length <= 30 ? draft.title : null);
    if (guide.groupId == null && suggestion != null) {
      guide.groupId = matchQuickCategory(
          _groups.where((group) => group.houseId == widget.house.id),
          kind,
          suggestion);
      if (guide.groupId == null) {
        final near = vinciNearMatch(suggestion, [
          for (final group in _groups
              .where((g) => g.houseId == widget.house.id && g.kind == kind))
            group.name,
          'Mercado',
          'Farmácia',
          'Combustível',
          'Restaurantes',
          'Transporte',
        ]);
        if (near != null) {
          return VinciMessage('Você quis dizer $near?', choices: [
            (
              label: 'Sim',
              select: (_) async {
                final next = guide.fork();
                next.entry = next.entry.guided(title: near);
                next.groupId = matchQuickCategory(_groups, kind, near);
                return _guideNext(next);
              }
            ),
            (label: 'Não', select: (_) async => _guideNext(guide)),
          ]);
        }
        if (widget.house.isAdmin) {
          return VinciMessage(
            'Não encontrei a tag $suggestion. Quer que eu crie?',
            choices: [
              (
                label: 'Sim',
                select: (_) async {
                  if (!_requireWriteAccess()) return null;
                  final groups = await _entryService.getGroups(widget.house.id);
                  var id = matchQuickCategory(groups, kind, suggestion);
                  List<EntryGroup> updated = groups;
                  if (id == null) {
                    final created = await _entryService.createGroup(
                        houseId: widget.house.id, name: suggestion, kind: kind);
                    updated = [...groups, created];
                    id = created.id;
                  }
                  if (mounted) setState(() => _groups = updated);
                  guide.groupId = id;
                  return _guideNext(guide);
                },
              ),
              (label: 'Não', select: (_) async => _guideNext(guide)),
            ],
          );
        }
        return VinciMessage(
          'Não encontrei a tag $suggestion. Um administrador da casa pode criá-la.',
          choices: [
            (label: 'Continuar', select: (_) async => _guideNext(guide))
          ],
        );
      }
    }
    return _guideNext(guide);
  }

  VinciMessage _guideNext(_VinciGuide guide) {
    return _previewVinci(guide);
  }

  VinciMessage _previewVinci(_VinciGuide guide) {
    final original = guide.entry;
    final cards = guide.cards
        .where((card) =>
            original.matchingCardIds.isEmpty ||
            original.matchingCardIds.contains(card.id))
        .toList();
    final card = guide.cards.where((c) => c.id == guide.cardId).firstOrNull ??
        (guide.payment == QuickPayment.credit &&
                cards.length == 1 &&
                !original.unnamedCatalogCard
            ? cards.single
            : null);
    if (!original.isIncome &&
        guide.payment == QuickPayment.credit &&
        card == null &&
        !guide.cardSkipped) {
      return VinciMessage(
        cards.isEmpty
            ? 'Nenhum cartão disponível. Como quer continuar?'
            : 'Qual cartão devo usar?',
        choices: [
          for (final item in cards)
            (
              label: '${item.name} · ${item.ownerName}',
              select: (_) async => _previewVinci(guide.fork()..cardId = item.id)
            ),
          (
            label: 'Conta',
            select: (_) async =>
                _previewVinci(guide.fork()..payment = QuickPayment.unspecified)
          ),
          if (cards.isEmpty)
            (
              label: 'Abrir formulário',
              select: (_) async =>
                  _previewVinci(guide.fork()..cardSkipped = true)
            ),
        ],
        onText: (raw) async {
          final matches = cards
              .where(
                  (c) => normalizeCardOwner(c.name) == normalizeCardOwner(raw))
              .toList();
          if (matches.length == 1)
            return _previewVinci(guide.fork()..cardId = matches.single.id);
          return _correctVinci(guide, raw);
        },
      );
    }
    final now = DateTime.now();
    final purchase =
        DateTime(now.year, now.month, now.day + original.purchaseDayOffset);
    final month =
        original.hasPurchaseDate ? monthStart(purchase) : guide.period;
    final invoice =
        card == null ? null : CardBillingCycle.forPurchase(card, purchase);
    final due = guide.dueDate ??
        original.dueDate(month) ??
        (!original.isIncome && card == null && original.dueToday
            ? purchase
            : invoice?.due);
    final category = _groups
        .where((g) => g.id == guide.groupId && g.houseId == widget.house.id)
        .firstOrNull;
    final count = original.installmentCount;
    final total = original.perInstallment && count != null
        ? original.amount * count
        : original.amount;
    return VinciMessage(
      '${money(total)} · ${original.title}',
      reviewPhrase: guide.phrase,
      draft: (
        entry: original.guided(
            payment: guide.payment,
            cardId: card?.id,
            recurring: guide.recurring,
            splitEqually: guide.split),
        groupId: category?.id,
        category: category?.name,
        dueDate: due,
        period: invoice?.month ?? month,
        purchaseDate: purchase,
        cardName: card?.name,
        responsible: guide.responsible,
        requestIds: guide.requestIds,
      ),
      onText: (text) => _correctVinci(guide, text),
    );
  }

  Future<VinciMessage?> _correctVinci(_VinciGuide guide, String raw) async {
    final text = normalizeCardOwner(raw);
    final next = guide.fork();
    if (text.startsWith('nao, foi ') || text.startsWith('na verdade foi ')) {
      final value = text.substring(text.lastIndexOf(' foi ') + 5).toUpperCase();
      final amount = tryParseMoney(value);
      if (amount == null || amount <= 0 || amount > 9999999999.99)
        return _previewVinci(guide);
      next.entry = next.entry.guided(amount: amount);
    } else if (text.startsWith('nome: ')) {
      next.entry =
          next.entry.guided(title: raw.substring(raw.indexOf(':') + 1).trim());
    } else if (text.contains('verdade e receita') || text == 'forma: entrada') {
      next.entry = QuickEntry(
          next.entry.title, next.entry.amount, QuickPayment.immediate,
          isIncome: true,
          hasPurchaseDate: next.entry.hasPurchaseDate,
          purchaseDayOffset: next.entry.purchaseDayOffset);
      next
        ..payment = QuickPayment.immediate
        ..cardId = null
        ..groupId = null
        ..dueDate = null
        ..split = false
        ..recurring = false;
    } else if (text.startsWith('muda a categoria para ')) {
      final name = raw.trim().substring('muda a categoria para '.length).trim();
      final kind = next.entry.isIncome ? EntryType.income : EntryType.expense;
      final id = matchQuickCategory(
          _groups.where((g) => g.houseId == widget.house.id), kind, name);
      if (id == null && normalizeCardOwner(name) != 'sem categoria') {
        return VinciMessage('Não encontrei essa categoria na casa.',
            reviewPhrase: guide.phrase,
            draft: _previewVinci(guide).draft,
            onText: (value) => _correctVinci(guide, value));
      }
      next.groupId = id;
    } else if (text.startsWith('vence dia ')) {
      final day = int.tryParse(text.substring(10));
      final month = guide.period;
      if (day == null ||
          day < 1 ||
          day > DateUtils.getDaysInMonth(month.year, month.month)) {
        return VinciMessage('Esse dia não existe no mês selecionado.',
            reviewPhrase: guide.phrase,
            draft: _previewVinci(guide).draft,
            onText: (answer) => _correctVinci(guide, answer));
      }
      next.dueDate = DateTime(month.year, month.month, day);
    } else if (text.startsWith('forma: ') || text.startsWith('troca para ')) {
      final name =
          text.startsWith('forma: ') ? text.substring(7) : text.substring(11);
      final cards =
          guide.cards.where((c) => normalizeCardOwner(c.name) == name).toList();
      if (cards.length == 1 || name.contains('cartao')) {
        if (next.entry.isIncome) return _previewVinci(guide);
        if (next.cardId != null && cards.isEmpty) {
          next.entry = next.entry.guided(payment: QuickPayment.credit);
        }
        next
          ..payment = QuickPayment.credit
          ..cardId = cards.firstOrNull?.id
          ..cardSkipped = false;
      } else if (const {'conta', 'pago', 'pix', 'pendente'}.contains(name)) {
        next
          ..payment = name == 'pago' || name == 'pix'
              ? QuickPayment.immediate
              : QuickPayment.unspecified
          ..cardId = null;
      } else {
        return _previewVinci(guide);
      }
    } else if (text.startsWith('divisao: ')) {
      final value = text.substring(9).trim();
      if (!const {'metade', 'sim', 'dividido', 'nao', 'sem divisao'}
          .contains(value)) return _previewVinci(guide);
      next.split = const {'metade', 'sim', 'dividido'}.contains(value);
    } else if (text.startsWith('repeticao: ')) {
      final value = text.substring(11).trim();
      if (!const {'todo mes', 'sim', 'nao', 'uma vez'}.contains(value))
        return _previewVinci(guide);
      next.recurring = const {'todo mes', 'sim'}.contains(value);
    } else if (text.startsWith('responsavel: ')) {
      final name = text.substring(13).trim();
      if (const {'eu', 'automatico'}.contains(name)) {
        next.responsible = null;
      } else {
        final rows = await MemberService()
            .getMembers(widget.house.id)
            .timeout(const Duration(seconds: 6));
        final names = rows
            .where((row) =>
                row.status == 'active' &&
                normalizeCardOwner(row.fullName ?? '') == name)
            .toList();
        if (names.length != 1) {
          return VinciMessage(
              'Não encontrei um único membro ativo com esse nome.',
              reviewPhrase: guide.phrase,
              draft: _previewVinci(guide).draft,
              onText: (value) => _correctVinci(guide, value));
        }
        next.responsible = names.single.fullName;
      }
    } else if (text.startsWith('parcelas: ')) {
      final count = int.tryParse(text.substring(10).trim());
      if (count == null || count < 1 || count > 60 || next.entry.isIncome)
        return _previewVinci(guide);
      final previous = next.entry.installmentCount;
      final total = next.entry.perInstallment && previous != null
          ? next.entry.amount * previous
          : next.entry.amount;
      next.entry = QuickEntry(next.entry.title, total, next.entry.payment,
          category: next.entry.category,
          dueDay: next.entry.dueDay,
          dueToday: next.entry.dueToday,
          hasPurchaseDate: next.entry.hasPurchaseDate,
          purchaseDayOffset: next.entry.purchaseDayOffset,
          installmentCount: count > 1 ? count : null);
    } else {
      return null;
    }
    return _previewVinci(next);
  }

  Future<List<EntryWriteReceipt>?> _saveVinci(VinciDraft draft) async {
    if (!_requireWriteAccess()) return null;
    final entry = draft.entry;
    final credit = !entry.isIncome && entry.payment == QuickPayment.credit;
    final cardId = credit ? entry.matchingCardIds.singleOrNull : null;
    final card = _attentionCards
        .where((card) =>
            card.id == cardId &&
            card.houseId == widget.house.id &&
            card.isActive)
        .firstOrNull;
    final count = entry.installmentCount;
    if (entry.needsReview ||
        entry.title.trim().isEmpty ||
        entry.amount <= 0 ||
        (credit && card == null) ||
        (entry.isIncome && count != null)) {
      throw StateError('Revise o lançamento.');
    }
    final purchase = draft.purchaseDate;
    final month = draft.period;
    final dueDate = draft.dueDate;
    final mode = entry.isIncome
        ? EntryMode.income
        : credit
            ? EntryMode.cardInvoice
            : EntryMode.fixedExpense;
    final paid = entry.isIncome || entry.payment == QuickPayment.immediate;
    final notes = [
      if (credit) 'Compra em ${dateLabel(purchase)}',
      if (entry.splitEqually && !entry.isIncome)
        'Divisão combinada: metade para cada pessoa.',
    ].join('\n');
    final receipts = <EntryWriteReceipt>[];
    while (draft.requestIds.length < (count ?? 1))
      draft.requestIds.add(newRequestId());
    if (count != null) {
      final cents = (entry.amount * 100).round();
      final installment = entry.perInstallment ? cents : cents ~/ count;
      await _entryService.createInstallments(
        requestIds: draft.requestIds.take(count).toList(),
        houseId: widget.house.id,
        groupId: draft.groupId,
        title: entry.title,
        installmentAmount: installment / 100,
        count: count,
        competenceMonth: month,
        dueDate: dueDate,
        notes: notes,
        mode: mode,
        cardId: cardId,
        responsible: draft.responsible,
        remainderCents: entry.perInstallment ? 0 : cents % count,
        onCreated: receipts.addAll,
      );
    } else {
      await _entryService.upsertEntry(
        requestId: draft.requestIds.first,
        houseId: widget.house.id,
        groupId: draft.groupId,
        title: entry.title,
        amount: entry.amount,
        type: entry.isIncome ? EntryType.income : EntryType.expense,
        status: paid ? EntryStatus.paid : EntryStatus.pending,
        competenceMonth: month,
        dueDate: dueDate,
        responsible: draft.responsible,
        notes: notes,
        isRecurring: entry.recurring && !credit,
        mode: mode,
        cardId: cardId,
        onCreated: receipts.addAll,
      );
    }
    if (mounted) _load();
    return receipts;
  }

  Future<bool> _openCardEntryForm(String cardId, {DateTime? month}) async {
    if (!_requireWriteAccess()) return false;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EntryFormScreen(
          house: widget.house,
          month: month ?? _month,
          groups: _groups,
          initialMode: EntryMode.cardInvoice,
          initialCardId: cardId,
        ),
      ),
    );

    return saved == true;
  }

  Future<void> _openModeEntries(String mode) async {
    if (mode == '__paid__' || mode == '__expenses__') {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ExpenseEntriesScreen(
            paidOnly: mode == '__paid__',
            house: widget.house,
            month: _month,
            groups: _groups,
            entries: _entries,
            onRefresh: _load,
            onPreviousMonth: () => _changeMonth(-1),
            onNextMonth: () => _changeMonth(1),
            onEdit: (entry) => _openEntryForm(entry: entry),
          ),
        ),
      );
      await _load();
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ModeEntriesScreen(
          house: widget.house,
          month: _month,
          mode: mode,
          groups: _groups,
          entries: _entries,
          onRefresh: _load,
          onPreviousMonth: () => _changeMonth(-1),
          onNextMonth: () => _changeMonth(1),
          onEdit: (entry) => _openEntryForm(entry: entry),
          onAdd: () => _openEntryForm(initialMode: mode),
        ),
      ),
    );
    await _load();
  }

  Future<void> _onFabPressed() async {
    final overdue = _vinciOverdue;
    final first = overdue.firstOrNull;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (first != null)
                ListTile(
                  leading: const Icon(Icons.event_busy_outlined),
                  title: Text(first.card?.name ?? first.entry.title,
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text('Vencido em ${dateLabel(first.due)}'
                      '${overdue.length > 1 ? ' · +${overdue.length - 1}' : ''}'),
                  trailing: TextButton(
                    onPressed: () => Navigator.pop(context, 'overdue'),
                    child: Text(first.card == null ? 'Pagar' : 'Ver fatura'),
                  ),
                ),
              ListTile(
                leading: const Icon(Icons.add_rounded),
                title: const Text('Novo lançamento'),
                onTap: () => Navigator.pop(context, 'new'),
              ),
              ListTile(
                leading: const Icon(Icons.chat_bubble_outline_rounded),
                title: const Text('Falar com o Vinci'),
                onTap: () => Navigator.pop(context, 'chat'),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case 'new':
        await _openEntryForm();
      case 'chat':
        await _openVinci(showOverdue: first != null);
      case 'overdue':
        if (first == null) return;
        final card = first.card;
        if (card == null) {
          await _payFromAttention(first.entry);
        } else {
          await _openAttentionInvoice(card, first.entry.competenceMonth);
        }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCardsTab = _index == _cardsTab;
    final isGoalsTab = _index == _goalsTab;
    final VoidCallback openCreation = switch (_index) {
      _cardsTab => () => _cardsScreenKey.currentState?.createCard(),
      _goalsTab => () => _goalsScreenKey.currentState?.createGoal(),
      _ => () => _openEntryForm(),
    };
    final pages = [
      DashboardScreen(
        house: widget.house,
        month: _month,
        groups: _groups,
        entries: _entries,
        loading: _loading,
        error: _error,
        goalContributions: _goalContributions,
        onPreviousMonth: () => _changeMonth(-1),
        onNextMonth: () => _changeMonth(1),
        onCurrentMonth: () => _setMonth(DateTime.now()),
        onRefresh: _load,
        onSwitchHouse: widget.onSwitchHouse,
        onAdd: () => _openEntryForm(),
        onEdit: (entry) => _openEntryForm(entry: entry),
        onOpenMode: _openModeEntries,
        onAddForMode: (mode) => _openEntryForm(initialMode: mode),
      ),
      MonthScreen(
        house: widget.house,
        month: _month,
        groups: _groups,
        entries: _entries,
        loading: _loading,
        error: _error,
        onPreviousMonth: () => _changeMonth(-1),
        onNextMonth: () => _changeMonth(1),
        onCurrentMonth: () => _setMonth(DateTime.now()),
        onRefresh: _load,
        onEdit: (entry) => _openEntryForm(entry: entry),
      ),
      CardsScreen(
        key: _cardsScreenKey,
        entriesLoading: _loading,
        entriesError: _error,
        house: widget.house,
        month: _month,
        entries: _entries,
        onRefresh: _load,
        onEditEntry: (entry) => _openEntryForm(entry: entry),
        onAddEntryForCard: _openCardEntryForm,
        canWrite: _access?.canWrite ?? true,
        onRequirePlan: () => _openPlans(),
        refreshToken: _tabTokens[_cardsTab] ?? 0,
      ),
      GoalsScreen(
        key: _goalsScreenKey,
        house: widget.house,
        canWrite: _access?.canWrite ?? true,
        onRequirePlan: () => _openPlans(),
        onRefresh: _load,
        refreshToken: _tabTokens[_goalsTab] ?? 0,
      ),
      ReportsScreen(
        key: ValueKey(widget.house.id),
        house: widget.house,
        month: _month,
        groups: _groups,
        goals: _attentionGoals,
        highlightedMonth: _sharedReportMonth,
        onMonthChanged: _setMonth,
        refreshToken: _loadRequest + (_tabTokens[_analysisTab] ?? 0),
        onAdd: () => _openEntryForm(),
        onShare: EntryService.assistantBackendEnabled && widget.house.isAdmin
            ? (period) async {
                await _entryService.shareReportMonth(widget.house.id, period);
                if (mounted) setState(() => _sharedReportMonth = period);
              }
            : null,
      ),
      SettingsScreen(
        refreshToken: _tabTokens[_settingsTab] ?? 0,
        house: widget.house,
        month: _month,
        groups: _groups,
        entries: _entries,
        onRefresh: _load,
        onSwitchHouse: widget.onSwitchHouse,
        onFamilyChanged: widget.onFamilyChanged,
        access: _access,
        onOpenPlans: () => _openPlans(),
      ),
    ];

    final trialDays = _access?.trialDaysRemaining;
    final showTrialNotice = _access?.status == HouseAccessStatus.inTrial &&
        [1, 3, 7].contains(trialDays) &&
        !_trialBannerDismissed;
    final readOnly = _access != null && !_access!.canWrite;

    return Scaffold(
      body: SafeArea(
          bottom: false,
          child: Column(
            children: [
              if (showTrialNotice)
                MaterialBanner(
                  content: Text(
                      'Seu teste termina em $trialDays ${trialDays == 1 ? 'dia' : 'dias'}.'),
                  leading: const Icon(Icons.hourglass_bottom_rounded),
                  actions: [
                    TextButton(
                      onPressed: () =>
                          setState(() => _trialBannerDismissed = true),
                      child: const Text('Dispensar'),
                    ),
                    TextButton(
                      onPressed: () => _openPlans(),
                      child: const Text('Ver planos'),
                    ),
                  ],
                ),
              if (readOnly)
                MaterialBanner(
                  content: const Text(
                      'Modo de consulta: seus dados continuam disponíveis.'),
                  leading: const Icon(Icons.lock_outline_rounded),
                  actions: [
                    TextButton(
                      onPressed: () => _openPlans(),
                      child: const Text('Ver planos'),
                    ),
                  ],
                ),
              Expanded(
                child: NotificationListener<ScrollNotification>(
                  onNotification: _fab.handle,
                  child: IndexedStack(
                    index: _index,
                    children: [
                      for (var i = 0; i < pages.length; i++)
                        _visitedTabs.contains(i)
                            ? pages[i]
                            : const SizedBox.shrink(),
                    ],
                  ),
                ),
              ),
            ],
          )),
      floatingActionButton: _index == _analysisTab || _index == _settingsTab
          ? null
          : ScrollAwareFab(
              controller: _fab,
              child: !widget.vinciEnabled || isCardsTab || isGoalsTab
                  ? (_index == 0 || _index == 1 || isCardsTab || isGoalsTab
                      ? FloatingActionButtonTheme(
                          data: FloatingActionButtonTheme.of(context).copyWith(
                            extendedSizeConstraints:
                                const BoxConstraints(minHeight: 56),
                          ),
                          child: FloatingActionButton.extended(
                            heroTag: 'new-entry',
                            extendedPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 8),
                            onPressed: openCreation,
                            label: ConstrainedBox(
                              // Reserve the margins of the floating button and its padding.
                              constraints: BoxConstraints(
                                maxWidth: (MediaQuery.sizeOf(context).width -
                                        MediaQuery.paddingOf(context)
                                            .horizontal -
                                        64)
                                    .clamp(0.0, double.infinity)
                                    .toDouble(),
                              ),
                              child: Text(
                                  isCardsTab
                                      ? 'Novo Cartão'
                                      : isGoalsTab
                                          ? 'Nova meta'
                                          : 'Novo lançamento',
                                  textAlign: TextAlign.center),
                            ),
                          ),
                        )
                      : FloatingActionButton(
                          heroTag: 'new-entry',
                          tooltip: 'Novo lançamento',
                          onPressed: () => _openEntryForm(),
                          child: const Icon(Icons.add_rounded),
                        ))
                  : FloatingActionButton(
                      heroTag: 'vinci-launcher',
                      onPressed: _onFabPressed,
                      tooltip:
                          _vinciHasAttention ? 'Vinci · Há vencidos' : 'Vinci',
                      clipBehavior: Clip.none,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          const ExcludeSemantics(
                            child: VinciMascot(
                                mood: VinciMood.idle,
                                size: 56,
                                deferLoad: true,
                                placeholder: VinciAvatar(size: 46)),
                          ),
                          Positioned(
                            right: -4,
                            bottom: -3,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(3),
                                child: Icon(Icons.add,
                                    size: 14,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onPrimary),
                              ),
                            ),
                          ),
                          if (_vinciHasAttention)
                            const Positioned(
                                top: -2,
                                right: -2,
                                child: Badge(key: ValueKey('vinci-overdue'))),
                          Positioned(
                            bottom: -11,
                            left: 0,
                            right: 0,
                            child: ExcludeSemantics(
                              child: Center(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color:
                                        Theme.of(context).colorScheme.surface,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 5),
                                    child: Text('Vinci',
                                        maxLines: 1,
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
      bottomNavigationBar: ShellNavigation(
        selectedIndex: _index,
        onSelected: _goToTab,
      ),
    );
  }
}

class _MonthData {
  final List<Entry> entries;
  final double goalContributions;

  const _MonthData(this.entries, this.goalContributions);
}

class _VinciGuide {
  _VinciGuide(this.phrase, this.entry, this.period, this.cards,
      {List<String>? ids})
      : payment = entry.payment,
        recurring = entry.recurring,
        split = entry.splitEqually,
        requestIds = ids ?? [];

  final String phrase;
  QuickEntry entry;
  final DateTime period;
  final List<OriaCardModel> cards;
  final List<String> requestIds;
  QuickPayment payment;
  String? groupId;
  String? cardId;
  String? responsible;
  DateTime? dueDate;
  bool recurring;
  bool split;
  bool cardSkipped = false;

  _VinciGuide fork() =>
      _VinciGuide(phrase, entry, period, cards, ids: requestIds)
        ..payment = payment
        ..groupId = groupId
        ..cardId = cardId
        ..responsible = responsible
        ..dueDate = dueDate
        ..recurring = recurring
        ..split = split
        ..cardSkipped = cardSkipped;
}
