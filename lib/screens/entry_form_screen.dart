import 'dart:async';

import '../widgets/oria_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/theme.dart';
import '../core/formatters.dart';
import '../core/friendly_error.dart';
import '../core/request_id.dart';
import '../core/status.dart';
import '../models/entry.dart';
import '../models/entry_group.dart';
import '../models/goal.dart';
import '../models/house.dart';
import '../models/oria_card.dart';
import '../services/auth_service.dart';
import '../services/card_service.dart';
import '../services/entry_service.dart';
import '../services/goal_service.dart';

String _entryCardDisplayName(OriaCardModel card) {
  final name = _entryCleanCardName(card.name, card.ownerName);
  if (card.ownerName.trim().isEmpty) return name;
  return '$name - ${card.ownerName.trim()}';
}

String _entryCleanCardName(String name, String ownerName) {
  var cleaned = name.trim();
  final owner = ownerName.trim();

  if (owner.isEmpty) return cleaned;

  final normalizedCleaned = cleaned.toLowerCase();
  final normalizedOwner = owner.toLowerCase();

  if (normalizedCleaned.endsWith(' $normalizedOwner')) {
    cleaned = cleaned.substring(0, cleaned.length - owner.length).trim();
  }

  if (normalizedCleaned.endsWith('- $normalizedOwner')) {
    cleaned = cleaned.substring(0, cleaned.length - owner.length - 1).trim();
  }

  return cleaned.isEmpty ? name.trim() : cleaned;
}

class EntryFormScreen extends StatefulWidget {
  final House house;
  final DateTime month;
  final List<EntryGroup> groups;
  final Entry? entry;
  final String? initialMode;
  final String? initialCardId;

  const EntryFormScreen({
    super.key,
    required this.house,
    required this.month,
    required this.groups,
    this.entry,
    this.initialMode,
    this.initialCardId,
  });

  @override
  State<EntryFormScreen> createState() => _EntryFormScreenState();
}

class _EntryFormScreenState extends State<EntryFormScreen> {
  final _auth = AuthService();
  final _service = EntryService();
  final _cardService = CardService();
  final _goalService = GoalService();
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _titleController;
  late final TextEditingController _amountController;
  late final TextEditingController _notesController;
  late final TextEditingController _installmentCountController;

  late List<EntryGroup> _groups;
  late String _mode;
  late String _type;
  late String _status;

  String _incomeDestination = 'home';

  String? _groupId;
  String? _cardId;
  String? _goalId;
  DateTime? _dueDate;
  bool _isRecurring = false;
  bool _isInstallmentPlan = false;
  bool _saving = false;
  String? _saveError;
  final String _requestId = newRequestId();
  final List<String> _installmentRequestIds = [];

  List<OriaCardModel> _cards = [];
  List<Goal> _goals = [];

  bool get _isIncome => _mode == EntryMode.income;
  bool get _isCard => _mode == EntryMode.cardInvoice;
  bool get _isGoal => _mode == EntryMode.goalContribution;
  bool get _usesTag => _mode == EntryMode.fixedExpense;
  bool get _incomeToGoal => _isIncome && _incomeDestination == 'goal';

  bool get _modeLocked => widget.initialMode != null || widget.entry != null;

  String get _currentUserLabel {
    final user = _auth.currentUser;
    final email = user?.email?.trim();
    if (email != null && email.isNotEmpty) return email;
    return 'usuário logado';
  }

  @override
  void initState() {
    super.initState();

    final entry = widget.entry;
    _groups = List<EntryGroup>.from(widget.groups);

    _titleController = TextEditingController(text: entry?.title ?? '');
    _amountController = TextEditingController(
      text: entry == null
          ? ''
          : entry.amount.toStringAsFixed(2).replaceAll('.', ','),
    );
    _notesController = TextEditingController(text: entry?.notes ?? '');
    _installmentCountController = TextEditingController(text: '2');

    _mode =
        entry?.mode ??
        widget.initialMode ??
        (entry?.type == EntryType.income
            ? EntryMode.income
            : EntryMode.fixedExpense);
    _type = entry?.type ?? _typeFromMode(_mode);
    _status = entry?.status ?? _defaultStatusForMode(_mode);
    _groupId = entry?.groupId ?? _defaultGroupId(_type, _mode);
    _cardId = entry?.cardId ?? widget.initialCardId;
    _goalId = entry?.goalId;
    _incomeDestination = entry?.goalId != null && _mode == EntryMode.income
        ? 'goal'
        : 'home';
    _dueDate = entry?.dueDate;
    _isRecurring = entry?.isRecurring ?? false;

    _loadAux();
  }

  Future<void> _loadAux() async {
    try {
      final cards = await _cardService.getCards(widget.house.id);
      final goals = await _goalService.getGoals(widget.house.id);

      if (!mounted) return;

      setState(() {
        _cards = cards;
        _goals = goals;
        _cardId ??= cards.isEmpty ? null : cards.first.id;
        _goalId ??= goals.isEmpty ? null : goals.first.id;
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _notesController.dispose();
    _installmentCountController.dispose();
    super.dispose();
  }

  String _typeFromMode(String mode) =>
      mode == EntryMode.income ? EntryType.income : EntryType.expense;

  String _defaultStatusForMode(String mode) {
    return mode == EntryMode.income ? EntryStatus.paid : EntryStatus.pending;
  }

  String _statusTitle() {
    if (_isIncome) {
      if (_status != EntryStatus.paid)
        return 'Entrada prevista, ainda não recebida';
      return _incomeToGoal
          ? 'Entrada recebida e enviada ao porquinho'
          : 'Entrada recebida automaticamente';
    }

    if (_status == EntryStatus.paid) return 'Já está marcado como pago';
    return 'Vai entrar como pendente';
  }

  String _statusSubtitle() {
    if (_isIncome) {
      if (_status != EntryStatus.paid)
        return 'Confirme o recebimento para incluir o valor no saldo realizado e no porquinho.';
      return _incomeToGoal
          ? 'O valor entra como recebido e também alimenta o porquinho escolhido.'
          : 'Entradas entram como dinheiro recebido.';
    }

    if (_status == EntryStatus.paid) {
      return 'Para desfazer, marque como pendente na lista do mês.';
    }
    return 'Depois é só marcar como pago quando quitar.';
  }

  String? _defaultGroupId(String type, String mode) {
    final needles = {
      EntryMode.income: ['entrada', 'receita'],
      EntryMode.cardInvoice: ['cart'],
      EntryMode.financing: ['moto', 'carro', 'financi'],
      EntryMode.goalContribution: ['porquinho', 'meta'],
      EntryMode.fixedExpense: ['casa', 'despesa', 'gasto', 'conta'],
    };

    final modeNeedles = needles[mode] ?? const <String>[];
    for (final needle in modeNeedles) {
      final found = _groups
          .where((g) => g.kind == type && g.name.toLowerCase().contains(needle))
          .toList();
      if (found.isNotEmpty) return found.first.id;
    }

    final byKind = _groups.where((group) => group.kind == type).toList();
    return byKind.isEmpty ? null : byKind.first.id;
  }

  String? _resolvedGroupId() {
    if (_usesTag) return _groupId;
    return _defaultGroupId(_type, _mode);
  }

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? widget.month,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );

    if (date != null) setState(() => _dueDate = date);
  }

  Future<void> _createTag() async {
    final controller = TextEditingController();

    final name = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Nova tag'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Nome da tag',
              hintText: 'Ex.: Casa, Moto, Mercado',
            ),
            onSubmitted: (_) =>
                Navigator.of(context).pop(controller.text.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(controller.text.trim()),
              child: const Text('Criar'),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (name == null || name.trim().length < 2) return;

    setState(() => _saving = true);

    try {
      final created = await _service.createGroup(
        houseId: widget.house.id,
        name: name,
        kind: _type,
      );

      if (!mounted) return;

      setState(() {
        _groups = [..._groups, created];
        _groupId = created.id;
      });
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não consegui criar a tag. Talvez ela já exista.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  OriaCardModel? _selectedCard() {
    for (final card in _cards) {
      if (card.id == _cardId) return card;
    }
    return null;
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;

    if (_isCard && _cardId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Crie ou selecione um cartão antes de salvar.'),
        ),
      );
      return;
    }

    if ((_isGoal || _incomeToGoal) && _goalId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Crie ou selecione um porquinho antes de salvar.'),
        ),
      );
      return;
    }

    setState(() {
      _saving = true;
      _saveError = null;
    });

    try {
      final amount = parseMoney(_amountController.text);
      final selectedCard = _selectedCard();
      final entryTitle = _isCard
          ? (selectedCard == null
                ? 'Cartão de crédito'
                : _entryCardDisplayName(selectedCard))
          : _titleController.text.trim();

      if (_isInstallmentPlan && _usesTag && widget.entry == null) {
        final installmentCount =
            int.tryParse(_installmentCountController.text) ?? 0;
        while (_installmentRequestIds.length < installmentCount) {
          _installmentRequestIds.add(
            _installmentRequestIds.isEmpty ? _requestId : newRequestId(),
          );
        }
        await _service.createInstallments(
          requestIds: _installmentRequestIds.take(installmentCount).toList(),
          houseId: widget.house.id,
          groupId: _resolvedGroupId(),
          title: entryTitle,
          installmentAmount: amount,
          count: installmentCount,
          competenceMonth: widget.month,
          dueDate: _dueDate,
          notes: _notesController.text,
          mode: _mode,
        );
      } else {
        await _service.upsertEntry(
          requestId: _requestId,
          id: widget.entry?.id,
          houseId: widget.house.id,
          groupId: _resolvedGroupId(),
          title: entryTitle,
          amount: amount,
          type: _type,
          status: _status,
          competenceMonth: widget.month,
          dueDate: _dueDate,
          responsible: null,
          notes: _notesController.text,
          isRecurring: _isRecurring,
          mode: _mode,
          cardId: _isCard ? _cardId : null,
          goalId: (_isGoal || _incomeToGoal) ? _goalId : null,
        );
      }

      // The database synchronizes the linked deposit in the same transaction.

      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop(true);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            widget.entry == null ? 'Lançamento salvo.' : 'Alterações salvas.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      // O aviso fica fixo acima do botão (não some como um SnackBar nem
      // fica escondido atrás do teclado) até a próxima tentativa.
      setState(() => _saveError = _saveErrorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _saveErrorMessage(Object error) {
    // Lançamentos usam um id gerado no aparelho (request id): repetir o
    // envio atualiza o mesmo registro em vez de criar outro.
    if (error is TimeoutException || isConnectionError(error)) {
      return 'Não foi salvo: a conexão demorou demais ou caiu. '
          'Confira a internet e toque em Salvar de novo. '
          'O lançamento não será duplicado.';
    }
    return 'Não foi salvo. ${friendlyError(error)}';
  }

  Future<void> _delete() async {
    final entry = widget.entry;
    if (entry == null) return;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Excluir lançamento?'),
        content: Text('Isso vai remover "${entry.title}" deste mês.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _saving = true);
    try {
      await _service.deleteEntry(entry.id);
    } catch (error) {
      if (mounted) {
        setState(() => _saveError = 'Não foi excluído. ${friendlyError(error)}');
      }
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }

    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop(true);
    messenger.showSnackBar(
      const SnackBar(content: Text('Lançamento excluído.')),
    );
  }

  void _changeMode(String mode) {
    setState(() {
      _mode = mode;
      _type = _typeFromMode(mode);
      _incomeDestination = 'home';
      if (mode != EntryMode.fixedExpense) _isInstallmentPlan = false;
      if (widget.entry == null) {
        _status = _defaultStatusForMode(mode);
      }
      _groupId = _defaultGroupId(_type, mode);
      if (mode == EntryMode.cardInvoice && _cards.isNotEmpty)
        _cardId ??= _cards.first.id;
      if (mode == EntryMode.goalContribution && _goals.isNotEmpty)
        _goalId ??= _goals.first.id;
    });
  }

  @override
  Widget build(BuildContext context) {
    final filteredGroups = _groups
        .where((group) => group.kind == _type)
        .toList();

    if (_usesTag &&
        _groupId != null &&
        !filteredGroups.any((group) => group.id == _groupId)) {
      _groupId = filteredGroups.isEmpty ? null : filteredGroups.first.id;
    }

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: Text(widget.entry == null ? 'Novo' : 'Editar'),
        actions: [
          if (widget.entry != null)
            IconButton(
              onPressed: _saving ? null : _delete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: Form(
            key: _formKey,
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 28),
              children: [
                Text(
                  _modeLocked ? _lockedTitle() : 'O que você vai lançar?',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _modeLocked
                      ? 'Esse lançamento já está na área certa. Preencha só o necessário.'
                      : 'Escolha o tipo, informe valor e detalhes.',
                  style: TextStyle(
                    color: OriaTheme.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 16),

                if (_modeLocked)
                  _LockedModeInfo(mode: _mode)
                else
                  _ModePicker(selected: _mode, onSelected: _changeMode),

                const SizedBox(height: 18),

                if (!_isCard) ...[
                  TextFormField(
                    controller: _titleController,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: 'Nome',
                      hintText: _hintForMode(),
                      prefixIcon: const Icon(Icons.edit_rounded),
                    ),
                    validator: (value) =>
                        (value == null || value.trim().isEmpty)
                        ? 'Informe o nome.'
                        : null,
                  ),
                  const SizedBox(height: 12),
                ],

                TextFormField(
                  controller: _amountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  textInputAction: TextInputAction.next,
                  onChanged: _isInstallmentPlan
                      ? (_) => setState(() {})
                      : null,
                  decoration: InputDecoration(
                    labelText: _isInstallmentPlan
                        ? 'Valor de cada parcela'
                        : 'Valor',
                    helperText: _isInstallmentPlan
                        ? 'Esse valor será lançado em cada mês.'
                        : null,
                    prefixText: 'R\$ ',
                    prefixIcon: const Icon(Icons.payments_rounded),
                  ),
                  validator: (value) => parseMoney(value ?? '') <= 0
                      ? 'Informe um valor válido.'
                      : null,
                ),
                const SizedBox(height: 12),

                if (_isIncome) ...[
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Já recebi este valor'),
                    value: _status == EntryStatus.paid,
                    onChanged: _saving
                        ? null
                        : (received) => setState(
                            () => _status = received
                                ? EntryStatus.paid
                                : EntryStatus.pending,
                          ),
                  ),
                  _IncomeDestinationPicker(
                    selected: _incomeDestination,
                    onSelected: (value) => setState(() {
                      _incomeDestination = value;
                      if (value == 'goal' && _goals.isNotEmpty)
                        _goalId ??= _goals.first.id;
                    }),
                  ),
                  const SizedBox(height: 12),
                ],

                if (_usesTag) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          initialValue: _groupId,
                          decoration: const InputDecoration(
                            labelText: 'Tag',
                            helperText: 'Ex.: Casa, Moto/Carro, Mercado',
                            prefixIcon: Icon(Icons.sell_rounded),
                          ),
                          items: filteredGroups
                              .map(
                                (group) => DropdownMenuItem<String?>(
                                  value: group.id,
                                  child: Text(group.name),
                                ),
                              )
                              .toList(),
                          onChanged: (value) =>
                              setState(() => _groupId = value),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: IconButton.filledTonal(
                          onPressed: _saving ? null : _createTag,
                          icon: const Icon(Icons.add_rounded),
                          tooltip: 'Criar tag',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                ],

                if (_isCard) ...[
                  DropdownButtonFormField<String?>(
                    initialValue: _cardId,
                    decoration: const InputDecoration(
                      labelText: 'Cartão lançado',
                      helperText: 'Usaremos o cartão selecionado como nome',
                      prefixIcon: OriaIcon(OriaGlyph.cards),
                    ),
                    items: _cards
                        .map(
                          (card) => DropdownMenuItem<String?>(
                            value: card.id,
                            child: Text(_entryCardDisplayName(card)),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => setState(() => _cardId = value),
                  ),
                  const SizedBox(height: 12),
                ],

                if (_isGoal || _incomeToGoal) ...[
                  DropdownButtonFormField<String?>(
                    initialValue: _goalId,
                    decoration: InputDecoration(
                      labelText: _incomeToGoal
                          ? 'Enviar para qual porquinho?'
                          : 'Porquinho',
                      helperText: _incomeToGoal
                          ? 'O valor também será somado ao porquinho'
                          : 'Esse lançamento já entra como porquinho',
                      prefixIcon: const OriaIcon(OriaGlyph.reserve),
                    ),
                    items: _goals
                        .map(
                          (goal) => DropdownMenuItem<String?>(
                            value: goal.id,
                            child: Text(goal.name),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => setState(() => _goalId = value),
                  ),
                  const SizedBox(height: 12),
                ],

                _StatusInfo(
                  title: _statusTitle(),
                  subtitle: _statusSubtitle(),
                  positive: _isIncome || _status == EntryStatus.paid,
                ),
                const SizedBox(height: 12),

                _UserInfo(label: _currentUserLabel),
                const SizedBox(height: 12),

                Card(
                  child: ListTile(
                    leading: const Icon(Icons.event_rounded),
                    title: const Text('Data'),
                    subtitle: Text(dateLabel(_dueDate)),
                    trailing: TextButton(
                      onPressed: _pickDate,
                      child: const Text('Escolher'),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                TextField(
                  controller: _notesController,
                  minLines: _isCard ? 4 : 2,
                  maxLines: _isCard ? 8 : 4,
                  decoration: InputDecoration(
                    labelText: _isCard ? 'Detalhes da fatura' : 'Observação',
                    hintText: _isCard
                        ? 'Opcional. Ex.:\nFutebol - R\$ 100,00\nAcademia - R\$ 100,00\nMercado - R\$ 250,00'
                        : 'Opcional',
                    prefixIcon: const Icon(Icons.notes_rounded),
                  ),
                ),
                const SizedBox(height: 12),

                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Repetir todo mês'),
                  subtitle: Text(
                    _isIncome
                        ? 'Para entradas que se repetem, como salário.'
                        : 'Para contas e gastos que continuam sem prazo final.',
                  ),
                  value: _isRecurring,
                  onChanged: (value) => setState(() {
                    _isRecurring = value;
                    if (value) _isInstallmentPlan = false;
                  }),
                ),
                if (_usesTag && widget.entry == null) ...[
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Parcelar esta conta'),
                    subtitle: const Text(
                      'Cria uma parcela em cada mês, sem usar cartão.',
                    ),
                    secondary: const Icon(Icons.format_list_numbered_rounded),
                    value: _isInstallmentPlan,
                    onChanged: (value) => setState(() {
                      _isInstallmentPlan = value;
                      if (value) _isRecurring = false;
                    }),
                  ),
                  if (_isInstallmentPlan) ...[
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: _installmentCountController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                      ],
                      decoration: const InputDecoration(
                        labelText: 'Número de parcelas',
                        hintText: 'Ex.: 10',
                        prefixIcon: Icon(Icons.numbers_rounded),
                        helperText: 'De 2 a 60 parcelas, contando este mês.',
                      ),
                      validator: (value) {
                        final count = int.tryParse(value ?? '');
                        if (count == null || count < 2 || count > 60) {
                          return 'Informe de 2 a 60 parcelas.';
                        }
                        return null;
                      },
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    Builder(
                      builder: (context) {
                        final count = int.tryParse(
                          _installmentCountController.text,
                        );
                        if (count == null || count < 2 || count > 60) {
                          return const SizedBox.shrink();
                        }
                        final installmentAmount = parseMoney(
                          _amountController.text,
                        );
                        return Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: OriaTheme.blue.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            '$count parcelas de ${money(installmentAmount)}. '
                            'Total: ${money(installmentAmount * count)}. '
                            'A primeira entra em ${monthLabel(widget.month)}.',
                            style: TextStyle(
                              color: OriaTheme.text,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
                const SizedBox(height: 18),
                if (_saveError != null) ...[
                  _SaveErrorBanner(message: _saveError!),
                  const SizedBox(height: 12),
                ],
                ElevatedButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Salvando...' : 'Salvar'),
                ),
                const SizedBox(height: 28),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _lockedTitle() {
    switch (_mode) {
      case EntryMode.income:
        return widget.entry == null ? 'Nova entrada' : 'Editar entrada';
      case EntryMode.cardInvoice:
        return widget.entry == null ? 'Nova compra no cartão' : 'Editar cartão';
      case EntryMode.goalContribution:
        return widget.entry == null ? 'Novo aporte' : 'Editar porquinho';
      default:
        return widget.entry == null ? 'Nova conta' : 'Editar conta';
    }
  }

  String _hintForMode() {
    switch (_mode) {
      case EntryMode.income:
        return 'Ex.: Salário, extra, décimo';
      case EntryMode.cardInvoice:
        return 'Ex.: Mercado, combustível, farmácia';
      case EntryMode.goalContribution:
        return 'Ex.: Aporte do mês';
      default:
        return 'Ex.: Luz, internet, aluguel';
    }
  }
}

class _LockedModeInfo extends StatelessWidget {
  final String mode;

  const _LockedModeInfo({required this.mode});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: OriaTheme.blueFill,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          OriaIcon(EntryMode.icon(mode), color: Colors.white),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              _label(mode),
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _label(String mode) {
    switch (mode) {
      case EntryMode.fixedExpense:
        return 'Contas';
      default:
        return EntryMode.label(mode);
    }
  }
}

class _UserInfo extends StatelessWidget {
  final String label;

  const _UserInfo({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: OriaTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.person_rounded, color: OriaTheme.blue),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Lançado por $label',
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

class _IncomeDestinationPicker extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelected;

  const _IncomeDestinationPicker({
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Destino da entrada',
          style: TextStyle(
            color: OriaTheme.muted,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              selected: selected == 'home',
              showCheckmark: false,
              avatar: Icon(
                Icons.home_rounded,
                size: 18,
                color: selected == 'home' ? Colors.white : OriaTheme.blue,
              ),
              label: const Text('Saldo da casa'),
              onSelected: (_) => onSelected('home'),
              selectedColor: OriaTheme.blueFill,
              backgroundColor: OriaTheme.surfaceAlt,
              side: BorderSide.none,
              labelStyle: TextStyle(
                color: selected == 'home' ? Colors.white : OriaTheme.blueDark,
                fontWeight: FontWeight.w800,
              ),
            ),
            ChoiceChip(
              selected: selected == 'goal',
              showCheckmark: false,
              avatar: OriaIcon(OriaGlyph.reserve,
                size: 18,
                color: selected == 'goal' ? Colors.white : OriaTheme.blue,
              ),
              label: const Text('Porquinho'),
              onSelected: (_) => onSelected('goal'),
              selectedColor: OriaTheme.blueFill,
              backgroundColor: OriaTheme.surfaceAlt,
              side: BorderSide.none,
              labelStyle: TextStyle(
                color: selected == 'goal' ? Colors.white : OriaTheme.blueDark,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SaveErrorBanner extends StatelessWidget {
  final String message;

  const _SaveErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: OriaTheme.errorSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: OriaTheme.errorBorder),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.error_outline_rounded, color: OriaTheme.danger),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: OriaTheme.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusInfo extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool positive;

  const _StatusInfo({
    required this.title,
    required this.subtitle,
    required this.positive,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: positive ? OriaTheme.successSoft : OriaTheme.surfaceAlt,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: positive ? OriaTheme.successBorder : OriaTheme.cardBorder,
        ),
      ),
      child: Row(
        children: [
          Icon(
            positive ? Icons.check_circle_rounded : Icons.schedule_rounded,
            color: positive ? OriaTheme.success : OriaTheme.blue,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    color: OriaTheme.text,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: OriaTheme.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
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

class _ModePicker extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onSelected;

  const _ModePicker({required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    const modes = [
      EntryMode.income,
      EntryMode.fixedExpense,
      EntryMode.cardInvoice,
      EntryMode.goalContribution,
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: modes.map((mode) {
        final isSelected = selected == mode;
        return ChoiceChip(
          selected: isSelected,
          showCheckmark: false,
          avatar: OriaIcon(
            EntryMode.icon(mode),
            size: 18,
            color: isSelected ? Colors.white : OriaTheme.blue,
          ),
          label: Text(EntryMode.label(mode)),
          onSelected: (_) => onSelected(mode),
          selectedColor: OriaTheme.blueFill,
          labelStyle: TextStyle(
            color: isSelected ? Colors.white : OriaTheme.blueDark,
            fontWeight: FontWeight.w800,
          ),
          side: BorderSide.none,
          backgroundColor: OriaTheme.surfaceAlt,
        );
      }).toList(),
    );
  }
}
