import '../widgets/oria_icon.dart';
import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/status.dart';
import '../models/entry.dart';
import '../models/entry_group.dart';
import '../models/house.dart';
import '../models/house_access.dart';
import '../services/entry_service.dart';
import '../services/goal_service.dart';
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

class ShellScreen extends StatefulWidget {
  final House house;
  final VoidCallback? onSwitchHouse;

  const ShellScreen({super.key, required this.house, this.onSwitchHouse});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> with WidgetsBindingObserver {
  final _entryService = EntryService();
  final _goalService = GoalService();
  late final _accessService = HouseAccessService();

  int _index = 0;
  DateTime _month = monthStart(DateTime.now());
  bool _loading = true;
  List<EntryGroup> _groups = [];
  List<Entry> _entries = [];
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

  String _monthKey(DateTime month) => '${month.year}-${month.month}';

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
    setState(() {
      _loading = true;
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
    }
  }

  void _changeMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta, 1);
      final cached = _monthCache[_monthKey(_month)];
      _entries = cached?.entries ?? [];
      _goalContributions = cached?.goalContributions ?? 0;
    });
    _load();
  }

  Future<void> _openEntryForm({Entry? entry, String? initialMode}) async {
    if (!_requireWriteAccess()) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EntryFormScreen(
          house: widget.house,
          month: _month,
          groups: _groups,
          entry: entry,
          initialMode: initialMode,
        ),
      ),
    );

    if (saved == true) {
      await _load();
    }
  }

  Future<bool> _openCardEntryForm(String cardId) async {
    if (!_requireWriteAccess()) return false;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EntryFormScreen(
          house: widget.house,
          month: _month,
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
    if (_index == 2) return; // cards screen has its own action button in header
    if (_index == 3) return; // goals screen has its own action button in header
    await _openEntryForm();
  }

  String _fabLabel() {
    switch (_index) {
      case 1:
        return 'Novo';
      case 0:
      default:
        return 'Novo';
    }
  }

  @override
  Widget build(BuildContext context) {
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
        onRefresh: _load,
        onSwitchHouse: widget.onSwitchHouse,
        onAdd: () => _openEntryForm(),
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
        onRefresh: _load,
        onEdit: (entry) => _openEntryForm(entry: entry),
      ),
      CardsScreen(
        key: ValueKey(widget.house.id),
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
        refreshToken: _tabTokens[2] ?? 0,
      ),
      GoalsScreen(
        house: widget.house,
        canWrite: _access?.canWrite ?? true,
        onRequirePlan: () => _openPlans(),
        onRefresh: _load,
        refreshToken: _tabTokens[3] ?? 0,
      ),
      SettingsScreen(
        house: widget.house,
        month: _month,
        groups: _groups,
        entries: _entries,
        onRefresh: _load,
        onSwitchHouse: widget.onSwitchHouse,
        access: _access,
        onOpenPlans: () => _openPlans(),
      ),
    ];

    final showFab = _index != 4 && _index != 2 && _index != 3;

    final trialDays = _access?.trialDaysRemaining;
    final showTrialNotice = _access?.status == HouseAccessStatus.inTrial &&
        [1, 3, 7].contains(trialDays) &&
        !_trialBannerDismissed;
    final readOnly = _access != null && !_access!.canWrite;

    return Scaffold(
      body: Column(
        children: [
          if (showTrialNotice)
            MaterialBanner(
              content: Text(
                  'Seu teste termina em $trialDays ${trialDays == 1 ? 'dia' : 'dias'}.'),
              leading: const Icon(Icons.hourglass_bottom_rounded),
              actions: [
                TextButton(
                  onPressed: () => setState(() => _trialBannerDismissed = true),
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
      ),
      floatingActionButton: showFab
          ? ScrollAwareFab(
              controller: _fab,
              child: FloatingActionButton.extended(
                onPressed: _onFabPressed,
                tooltip: 'Novo lançamento',
                icon: const Icon(Icons.add),
                label: Text(_fabLabel()),
                extendedPadding: const EdgeInsets.symmetric(horizontal: 22),
                elevation: 5,
              ),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() {
          // Voltar a uma aba já aberta atualiza os dados dela sem apagar
          // o que já está na tela.
          if (_visitedTabs.contains(value) && value != _index) {
            _tabTokens[value] = (_tabTokens[value] ?? 0) + 1;
          }
          _visitedTabs.add(value);
          _index = value;
          _fab.show();
        }),
        destinations: const [
          NavigationDestination(
            icon: OriaIcon(OriaGlyph.home),
            label: 'Início',
          ),
          NavigationDestination(
            icon: OriaIcon(OriaGlyph.month),
            label: 'Mês',
          ),
          NavigationDestination(
            icon: OriaIcon(OriaGlyph.cards),
            label: 'Cartões',
          ),
          NavigationDestination(
            icon: OriaIcon(OriaGlyph.reserve),
            label: 'Metas',
          ),
          NavigationDestination(
            icon: OriaIcon(OriaGlyph.settings),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
}

class _MonthData {
  final List<Entry> entries;
  final double goalContributions;

  const _MonthData(this.entries, this.goalContributions);
}
