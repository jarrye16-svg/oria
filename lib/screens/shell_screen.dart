import '../widgets/oria_icon.dart';
import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/status.dart';
import '../models/entry.dart';
import '../models/entry_group.dart';
import '../models/house.dart';
import '../services/entry_service.dart';
import '../services/goal_service.dart';
import 'cards_screen.dart';
import 'dashboard_screen.dart';
import 'entry_form_screen.dart';
import 'goals_screen.dart';
import 'mode_entries_screen.dart';
import 'month_screen.dart';
import 'expense_entries_screen.dart';
import 'settings_screen.dart';

class ShellScreen extends StatefulWidget {
  final House house;
  final VoidCallback? onSwitchHouse;

  const ShellScreen({super.key, required this.house, this.onSwitchHouse});

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  final _entryService = EntryService();
  final _goalService = GoalService();

  int _index = 0;
  DateTime _month = monthStart(DateTime.now());
  bool _loading = true;
  List<EntryGroup> _groups = [];
  List<Entry> _entries = [];
  double _goalContributions = 0;
  String? _error;
  int _loadRequest = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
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
      _entries = [];
      _goalContributions = 0;
    });
    _load();
  }

  Future<void> _openEntryForm({Entry? entry, String? initialMode}) async {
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
      ),
      GoalsScreen(
        house: widget.house,
        onRefresh: _load,
      ),
      SettingsScreen(
        house: widget.house,
        month: _month,
        groups: _groups,
        entries: _entries,
        onRefresh: _load,
        onSwitchHouse: widget.onSwitchHouse,
      ),
    ];

    final showFab = _index != 4 && _index != 2 && _index != 3;

    return Scaffold(
      body: pages[_index],
      floatingActionButton: showFab
          ? FloatingActionButton.extended(
              onPressed: _onFabPressed,
              icon: const Icon(Icons.add),
              label: Text(_fabLabel()),
              extendedPadding: const EdgeInsets.symmetric(horizontal: 22),
              elevation: 5,
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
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
