import '../widgets/oria_icon.dart';
import '../core/friendly_error.dart';
import '../core/request_id.dart';
import '../widgets/form_error_banner.dart';
import '../widgets/loading_month_box.dart';

import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../core/formatters.dart';
import '../models/goal.dart';
import '../models/house.dart';
import '../services/goal_service.dart';

class GoalsScreen extends StatefulWidget {
  final House house;
  final Future<void> Function() onRefresh;
  final bool canWrite;
  final VoidCallback? onRequirePlan;

  /// Muda a cada volta para a aba: recarrega mantendo a lista visível.
  final int refreshToken;

  const GoalsScreen({
    super.key,
    required this.house,
    required this.onRefresh,
    this.canWrite = true,
    this.onRequirePlan,
    this.refreshToken = 0,
  });

  @override
  GoalsScreenState createState() => GoalsScreenState();
}

class GoalsScreenState extends State<GoalsScreen>
    with SingleTickerProviderStateMixin {
  final _service = GoalService();
  late final _celebration = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 680));
  late final _celebrationScale = _celebration.drive(TweenSequence<double>([
    TweenSequenceItem(tween: Tween<double>(begin: 1, end: 1.07), weight: 42),
    TweenSequenceItem(tween: Tween<double>(begin: 1.07, end: 1), weight: 58),
  ]));
  String? _celebratingGoal;

  bool _loading = true;
  String? _error;
  List<Goal> _goals = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _celebration.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(GoalsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.house.id != widget.house.id) {
      _goals = [];
      _celebratingGoal = null;
      _celebration.stop();
      _load();
    } else if (oldWidget.refreshToken != widget.refreshToken) {
      _load();
    }
  }

  int _request = 0;

  Future<void> _load({String? celebrateGoal, bool created = false}) async {
    final request = ++_request;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final goals = await _service.getGoals(widget.house.id);
      if (!mounted || request != _request) return;
      final previous =
          _goals.where((goal) => goal.id == celebrateGoal).firstOrNull;
      final updated =
          goals.where((goal) => goal.id == celebrateGoal).firstOrNull;
      final reached = (previous == null ? created : !_isConquered(previous)) &&
          updated != null &&
          _isConquered(updated) &&
          !MediaQuery.disableAnimationsOf(context) &&
          !MediaQuery.accessibleNavigationOf(context);
      setState(() {
        _goals = goals;
        _loading = false;
        if (reached) _celebratingGoal = celebrateGoal;
      });
      if (reached) _celebration.forward(from: 0);
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _error = 'Não consegui abrir a tela do porquinho agora.';
      });
    }
  }

  Future<void> _reload({String? celebrateGoal, bool created = false}) async {
    await _load(celebrateGoal: celebrateGoal, created: created);
    await widget.onRefresh();
  }

  Future<void> createGoal() => _openGoalForm();

  Future<void> _openGoalForm([Goal? goal]) async {
    if (!widget.canWrite) {
      widget.onRequirePlan?.call();
      return;
    }
    final savedId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _GoalForm(house: widget.house, goal: goal),
    );

    if (savedId != null) {
      await _reload(celebrateGoal: savedId, created: goal == null);
    }
  }

  Future<void> _openMovement(Goal goal) async {
    if (!widget.canWrite) {
      widget.onRequirePlan?.call();
      return;
    }
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _MovementForm(house: widget.house, goal: goal),
    );

    if (saved == true) {
      await _reload(celebrateGoal: goal.id);
    }
  }

  Future<void> _showHistory(Goal goal) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Histórico: ${goal.name}'),
        content: SizedBox(
          width: 420,
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: _service.getMovements(goal.id),
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const SizedBox(
                  height: 90,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return const Text('Não consegui carregar o histórico agora.');
              }
              final movements = snapshot.data ?? const [];
              if (movements.isEmpty)
                return const Text('Ainda não há aportes ou retiradas.');
              return SizedBox(
                height: 360,
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: movements.length,
                  itemBuilder: (context, index) {
                    final movement = movements[index];
                    final date = DateTime.tryParse('${movement['created_at']}')
                        ?.toLocal();
                    final dateLabel = date == null
                        ? ''
                        : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
                    final deposit = movement['kind'] == 'deposit';
                    final amount = (movement['amount'] as num).toDouble();
                    final note = (movement['note'] as String?)?.trim();
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                          '${deposit ? 'Aporte' : 'Retirada'} • ${money(amount)}'),
                      subtitle: Text([
                        dateLabel,
                        if (note?.isNotEmpty == true) note!
                      ].where((part) => part.isNotEmpty).join(' · ')),
                    );
                  },
                ),
              );
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Fechar'))
        ],
      ),
    );
  }

  Future<void> _deleteGoal(Goal goal) async {
    if (!widget.canWrite) {
      widget.onRequirePlan?.call();
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Apagar porquinho?'),
        content: Text(
          'O porquinho "${goal.name}" será apagado junto com o histórico de aportes e retiradas. Essa ação não pode ser desfeita.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: OriaTheme.danger),
            child: const Text('Apagar'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _service.deleteGoal(goal.id);
      await _reload();

      if (!mounted) return;

      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Porquinho apagado.')));
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(error))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: RefreshIndicator(
            onRefresh: _reload,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 112),
              children: [
                _GoalsHeader(
                  goals: (!_loading && _error == null) || _goals.isNotEmpty
                      ? _goals
                      : null,
                ),
                const SizedBox(height: 12),
                if (_loading)
                  const LinearProgressIndicator(
                      semanticsLabel: 'Atualizando metas'),
                if (_error != null) ...[
                  _ErrorCard(
                    title: 'Metas indisponíveis',
                    message: _error!,
                    onRetry: _reload,
                  ),
                  if (_goals.isNotEmpty) const SizedBox(height: 12),
                ],
                if (_loading && _goals.isEmpty)
                  const LoadingBox(label: 'Carregando metas...')
                else if (_error == null && _goals.isEmpty)
                  const _EmptyGoals(),
                for (final goal in _goals)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _GoalCard(
                      key: ValueKey(goal.id),
                      goal: goal,
                      celebration: _celebratingGoal == goal.id
                          ? _celebrationScale
                          : null,
                      onEdit: () => _openGoalForm(goal),
                      onDelete: () => _deleteGoal(goal),
                      onHistory: () => _showHistory(goal),
                      onMovement: () => _openMovement(goal),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

bool _isConquered(Goal goal) =>
    goal.targetAmount > 0 && goal.currentAmount >= goal.targetAmount;

class _GoalsHeader extends StatelessWidget {
  const _GoalsHeader({required this.goals});
  final List<Goal>? goals;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final rows = goals;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Porquinhos',
            style: theme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('Transforme seus planos em conquistas.',
            style: theme.bodyMedium?.copyWith(color: OriaTheme.muted)),
        if (rows != null) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: OriaTheme.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: OriaTheme.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 13, 16, 15),
                  decoration: BoxDecoration(
                    borderRadius:
                        const BorderRadius.vertical(top: Radius.circular(19)),
                    gradient: LinearGradient(
                      colors: [OriaTheme.heroStart, OriaTheme.heroEnd],
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Total reservado',
                          style:
                              theme.labelLarge?.copyWith(color: Colors.white)),
                      const SizedBox(height: 2),
                      Text(
                        money(rows.fold(
                            0.0, (sum, goal) => sum + goal.currentAmount)),
                        style: theme.headlineMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Wrap(spacing: 20, runSpacing: 6, children: [
                    Text(
                      '${rows.where((goal) => goal.isActive && !_isConquered(goal)).length} em andamento',
                      style:
                          theme.labelLarge?.copyWith(color: OriaTheme.blueDark),
                    ),
                    Text(
                      '${rows.where(_isConquered).length} de ${rows.length} conquistadas',
                      style: theme.labelLarge?.copyWith(
                        color: rows.any(_isConquered)
                            ? OriaTheme.success
                            : OriaTheme.muted,
                      ),
                    ),
                  ]),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

enum _GoalAction { edit, delete }

class _GoalCard extends StatelessWidget {
  const _GoalCard({
    super.key,
    required this.goal,
    required this.celebration,
    required this.onEdit,
    required this.onDelete,
    required this.onHistory,
    required this.onMovement,
  });

  final Goal goal;
  final Animation<double>? celebration;
  final VoidCallback onEdit, onDelete, onHistory, onMovement;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    final conquered = _isConquered(goal);
    final rawProgress = goal.targetAmount > 0
        ? goal.currentAmount * 100 / goal.targetAmount
        : 0;
    final percent = (rawProgress * 10).floor() / 10;
    final progressLabel =
        '${percent.toStringAsFixed(percent % 1 == 0 ? 0 : 1).replaceAll('.', ',')}%';
    final accent = conquered ? OriaTheme.success : OriaTheme.blue;
    final description = [
      goal.ownerName.trim().isEmpty ? 'Casa' : goal.ownerName.trim(),
      if (goal.targetDate case final date?) 'Até ${dateLabel(date)}',
      if (!goal.isActive) 'Inativa',
    ].join(' · ');
    final message = Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(Icons.check_circle_outline, size: 16, color: OriaTheme.success),
      const SizedBox(width: 6),
      Flexible(
        child: Text('Meta conquistada!',
            style: theme.labelLarge?.copyWith(
                color: OriaTheme.success, fontWeight: FontWeight.w800)),
      ),
    ]);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 8),
      decoration: BoxDecoration(
        color: OriaTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: conquered ? OriaTheme.successSoft : OriaTheme.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(_goalIcon(goal.name), size: 21, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(goal.name,
                  style:
                      theme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              Text(description,
                  style: theme.bodySmall?.copyWith(color: OriaTheme.muted)),
            ]),
          ),
          PopupMenuButton<_GoalAction>(
            tooltip: 'Opções de ${goal.name}',
            icon: const Icon(Icons.more_vert),
            onSelected: (action) {
              switch (action) {
                case _GoalAction.edit:
                  onEdit();
                case _GoalAction.delete:
                  onDelete();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: _GoalAction.edit, child: Text('Editar')),
              PopupMenuItem(value: _GoalAction.delete, child: Text('Apagar')),
            ],
          ),
        ]),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: conquered ? OriaTheme.paidSurface : OriaTheme.soft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(money(goal.currentAmount),
                          style: theme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w900,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ])),
                      Text('de ${money(goal.targetAmount)}',
                          style: theme.bodySmall
                              ?.copyWith(color: OriaTheme.muted)),
                    ],
                  ),
                  ExcludeSemantics(
                    excluding: rawProgress <= 100,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: conquered
                            ? OriaTheme.successSoft
                            : OriaTheme.blueSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 5),
                        child: Text(progressLabel,
                            style: theme.labelLarge?.copyWith(
                                color: conquered
                                    ? OriaTheme.success
                                    : OriaTheme.blueDark,
                                fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: LinearProgressIndicator(
                  value: goal.progress,
                  color: accent,
                  minHeight: 6,
                  backgroundColor: conquered
                      ? OriaTheme.successBorder
                      : OriaTheme.cardBorder,
                  semanticsLabel: 'Progresso de ${goal.name}',
                ),
              ),
              const SizedBox(height: 7),
              if (conquered)
                if (celebration case final scale?)
                  ScaleTransition(
                    key: const ValueKey('goal-celebration'),
                    alignment: Alignment.centerLeft,
                    scale: scale,
                    child: message,
                  )
                else
                  message
              else
                Text('Faltam ${money(goal.remaining)}',
                    style: theme.bodySmall?.copyWith(color: OriaTheme.muted)),
            ],
          ),
        ),
        const SizedBox(height: 3),
        OverflowBar(
          spacing: 6,
          overflowSpacing: 3,
          alignment: MainAxisAlignment.spaceBetween,
          overflowAlignment: OverflowBarAlignment.end,
          children: [
            TextButton(onPressed: onHistory, child: const Text('Histórico')),
            FilledButton(
                onPressed: onMovement, child: const Text('Movimentar')),
          ],
        ),
      ]),
    );
  }

  IconData _goalIcon(String title) {
    final name = title.toLowerCase();
    if (RegExp(r'\b(viagem|férias|ferias|intercâmbio)\b').hasMatch(name)) {
      return Icons.flight_takeoff_rounded;
    }
    if (RegExp(r'\b(casa|apartamento|reforma|imóvel)\b').hasMatch(name)) {
      return Icons.home_outlined;
    }
    if (RegExp(r'\b(carro|moto|veículo)\b').hasMatch(name)) {
      return Icons.directions_car_outlined;
    }
    if (RegExp(r'\b(emergência|emergencia|segurança)\b').hasMatch(name)) {
      return Icons.shield_outlined;
    }
    return Icons.savings_outlined;
  }
}

class _ErrorCard extends StatelessWidget {
  final String title;
  final String message;
  final Future<void> Function() onRetry;

  const _ErrorCard({
    required this.title,
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(22),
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
          const SizedBox(height: 8),
          Text(
            message,
            style: TextStyle(
              color: OriaTheme.muted,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Tentar novamente'),
          ),
        ],
      ),
    );
  }
}

class _EmptyGoals extends StatelessWidget {
  const _EmptyGoals();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: OriaTheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OriaIcon(OriaGlyph.reserve, color: OriaTheme.blue, size: 28),
          const SizedBox(height: 10),
          Text('Nenhum porquinho criado',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text('Use Nova meta para começar a guardar para um plano seu.',
              style: TextStyle(color: OriaTheme.muted)),
        ],
      ),
    );
  }
}

class _GoalForm extends StatefulWidget {
  final House house;
  final Goal? goal;
  const _GoalForm({required this.house, this.goal});

  @override
  State<_GoalForm> createState() => _GoalFormState();
}

class _GoalFormState extends State<_GoalForm> {
  final _service = GoalService();
  final _name = TextEditingController();
  final _target = TextEditingController();
  final _current = TextEditingController();
  final _owner = TextEditingController();
  final String _requestId = newRequestId();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final g = widget.goal;
    _name.text = g?.name ?? '';
    _target.text = g == null ? '' : formatMoneyInputValue(g.targetAmount);
    _current.text = g == null ? '0,00' : formatMoneyInputValue(g.currentAmount);
    _owner.text = g?.ownerName ?? 'Casa';
  }

  @override
  void dispose() {
    _name.dispose();
    _target.dispose();
    _current.dispose();
    _owner.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    // Antes, nome ou valor inválidos simplesmente não faziam nada.
    if (_name.text.trim().length < 2) {
      setState(() => _error = 'Informe o nome da meta (pelo menos 2 letras).');
      return;
    }
    if (parseMoney(_target.text) <= 0) {
      setState(() => _error = 'Informe o valor alvo da meta.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _service.upsertGoal(
        id: widget.goal?.id,
        requestId: _requestId,
        houseId: widget.house.id,
        name: _name.text,
        targetAmount: parseMoney(_target.text),
        currentAmount: parseMoney(_current.text),
        ownerName: _owner.text,
        targetDate: widget.goal?.targetDate,
        isActive: widget.goal?.isActive ?? true,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(widget.goal?.id ?? _requestId);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            widget.goal == null ? 'Meta criada.' : 'Alterações salvas.',
          ),
        ),
      );
    } catch (error) {
      // O SnackBar ficava atrás desta janela: o erro agora fica nela.
      if (mounted) setState(() => _error = saveErrorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 18,
          bottom: MediaQuery.of(context).viewInsets.bottom + 18,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.goal == null ? 'Nova meta' : 'Editar meta',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Nome da meta'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _target,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Valor alvo',
                  prefixText: 'R\$ ',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _current,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Valor atual',
                  prefixText: 'R\$ ',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _owner,
                decoration: const InputDecoration(
                  labelText: 'Dono do porquinho',
                ),
              ),
              const SizedBox(height: 16),
              if (_error != null) ...[
                FormErrorBanner(message: _error!),
                const SizedBox(height: 12),
              ],
              ElevatedButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Salvando...' : 'Salvar meta'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MovementForm extends StatefulWidget {
  final House house;
  final Goal goal;
  const _MovementForm({required this.house, required this.goal});

  @override
  State<_MovementForm> createState() => _MovementFormState();
}

class _MovementFormState extends State<_MovementForm> {
  final _service = GoalService();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String _kind = 'deposit';
  final String _requestId = newRequestId();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final amount = parseMoney(_amount.text);
    if (amount <= 0 || !amount.isFinite) {
      setState(() => _error = 'Informe um valor maior que zero.');
      return;
    }
    if (_kind == 'withdraw' && amount > widget.goal.currentAmount) {
      setState(
        () => _error = 'O valor da retirada supera o saldo do porquinho.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await _service.addMovement(
        requestId: _requestId,
        houseId: widget.house.id,
        goalId: widget.goal.id,
        amount: amount,
        kind: _kind,
        note: _note.text,
      );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(true);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _kind == 'deposit' ? 'Aporte registrado.' : 'Retirada registrada.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) setState(() => _error = saveErrorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 18,
          right: 18,
          top: 18,
          bottom: MediaQuery.of(context).viewInsets.bottom + 18,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Movimentar ${widget.goal.name}',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'deposit', label: Text('Aporte')),
                ButtonSegment(value: 'withdraw', label: Text('Retirada')),
              ],
              selected: {_kind},
              onSelectionChanged: (v) => setState(() => _kind = v.first),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              inputFormatters: const [MoneyInputFormatter()],
              decoration: const InputDecoration(
                labelText: 'Valor',
                prefixText: 'R\$ ',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _note,
              decoration: const InputDecoration(labelText: 'Observação'),
            ),
            const SizedBox(height: 16),
            if (_error != null) ...[
              FormErrorBanner(message: _error!),
              const SizedBox(height: 12),
            ],
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Salvando...' : 'Salvar movimentação'),
            ),
          ],
        ),
      ),
    );
  }
}
