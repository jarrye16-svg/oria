import 'dart:async';

import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../core/quick_entry.dart';
import '../core/vinci_language.dart';
import '../services/entry_service.dart';
import '../widgets/vinci_mascot.dart';

typedef VinciDraft = ({
  QuickEntry entry,
  String? groupId,
  String? category,
  DateTime? dueDate,
  DateTime period,
  DateTime purchaseDate,
  String? cardName,
  String? responsible,
  List<String> requestIds,
});
typedef VinciChoice = ({
  String label,
  Future<VinciMessage?> Function(BuildContext) select,
});

class VinciMessage {
  final String text;
  final bool fromUser;
  final String? reviewPhrase;
  final bool needsAmount;
  final bool unsure;
  final bool showAttention;
  final int? tab;
  final DateTime? period;
  final String? source;
  final List<EntryWriteReceipt> receipts;
  final String? actionDescription;
  final DateTime? actionTime;
  final VinciDraft? draft;
  final List<VinciChoice> choices;
  final Future<VinciMessage?> Function(String)? onText;

  const VinciMessage(
    this.text, {
    this.fromUser = false,
    this.reviewPhrase,
    this.needsAmount = false,
    this.unsure = false,
    this.showAttention = false,
    this.tab,
    this.period,
    this.source,
    this.receipts = const [],
    this.actionDescription,
    this.actionTime,
    this.draft,
    this.choices = const [],
    this.onText,
  });
}

class VinciScreen extends StatefulWidget {
  final String houseName;
  final DateTime month;
  final List<VinciMessage> conversation;
  final List<String> suggestions;
  final Widget? attention;
  final bool hasAttention;
  final bool openAttention;
  final bool celebrateGoal;
  final Future<VinciMessage> Function(String text) onAsk;
  final Future<List<EntryWriteReceipt>?> Function(
      BuildContext, String text, VinciDraft?) onReview;
  final Future<int> Function(List<EntryWriteReceipt>) onUndo;
  final Future<List<EntryWriteReceipt>?> Function(VinciDraft)? onSave;
  final void Function(int, DateTime?) onNavigate;

  const VinciScreen(
      {super.key,
      required this.houseName,
      required this.month,
      required this.conversation,
      required this.suggestions,
      this.attention,
      this.hasAttention = false,
      this.openAttention = false,
      this.celebrateGoal = false,
      required this.onAsk,
      required this.onReview,
      this.onSave,
      required this.onUndo,
      required this.onNavigate});

  @override
  State<VinciScreen> createState() => _VinciScreenState();
}

class _VinciScreenState extends State<VinciScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final _attentionController = ExpansibleController();
  final _attentionKey = GlobalKey();
  bool _busy = false;
  bool _reviewing = false;
  final _inputFocus = FocusNode();
  final _steps = <VinciMessage>[];
  VinciMessage? _paused;
  VinciMood _mood = VinciMood.idle;
  Timer? _moodTimer;

  @override
  void initState() {
    super.initState();
    if (widget.celebrateGoal) {
      _setMood(VinciMood.celebrating, settle: true);
      widget.conversation
          .add(const VinciMessage('A casa alcançou uma meta!', tab: 3));
    } else if (widget.hasAttention) {
      _setMood(VinciMood.alert, settle: true);
    }
    if (widget.openAttention) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _showAttention();
      });
    }
  }

  void _setMood(VinciMood mood, {bool settle = false}) {
    _moodTimer?.cancel();
    if (_mood != mood) setState(() => _mood = mood);
    if (settle) {
      _moodTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) _setMood(VinciMood.idle);
      });
    }
  }

  @override
  void dispose() {
    _moodTimer?.cancel();
    _attentionController.dispose();
    _scroll.dispose();
    _text.dispose();
    _inputFocus.dispose();
    super.dispose();
  }

  void _toEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        final end = _scroll.position.maxScrollExtent;
        if (MediaQuery.disableAnimationsOf(context)) {
          _scroll.jumpTo(end);
        } else {
          _scroll.animateTo(end,
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut);
        }
      }
    });
  }

  void _showAttention() {
    final section = _attentionKey.currentContext;
    if (section == null) return;
    _attentionController.expand();
    _setMood(VinciMood.alert, settle: true);
    Scrollable.ensureVisible(section,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 180));
  }

  Future<void> _ask(String raw) async {
    if (_busy || raw.trim().isEmpty) return;
    final text = raw.trim();
    final previous = widget.conversation.lastOrNull;
    final command = vinciCommand(text);
    if (command == VinciCommand.undo) {
      final index =
          widget.conversation.lastIndexWhere((m) => m.receipts.isNotEmpty);
      if (index >= 0) {
        _text.clear();
        await _undo(index, widget.conversation[index]);
        return;
      }
    }
    if (command == VinciCommand.cancel &&
        previous != null &&
        _isDraft(previous)) {
      _text.clear();
      _pause(previous);
      return;
    }
    if (command == VinciCommand.resume && _paused != null) {
      _text.clear();
      _resume();
      return;
    }
    if (command == VinciCommand.back && _steps.isNotEmpty) {
      _text.clear();
      _back();
      return;
    }
    final phrase = previous?.needsAmount == true &&
            RegExp(r'^(?:R\$\s*)?\d[\d.,]*$').hasMatch(text)
        ? '${previous!.reviewPhrase} $text'
        : text;
    FocusScope.of(context).unfocus();
    _text.clear();
    _setMood(VinciMood.thinking);
    setState(() {
      _busy = true;
      _discardChoices();
      widget.conversation.add(VinciMessage(text, fromUser: true));
    });
    _toEnd();
    try {
      final continuation = await previous?.onText?.call(text);
      final answer = continuation ?? await widget.onAsk(phrase);
      if (!mounted) return;
      if (continuation != null && previous != null) {
        _steps.add(previous);
      } else {
        _steps.clear();
      }
      setState(() => widget.conversation.add(answer));
      _setMood(
          answer.needsAmount || answer.unsure
              ? VinciMood.unsure
              : VinciMood.replied,
          settle: true);
    } catch (_) {
      if (mounted) _setMood(VinciMood.unsure, settle: true);
      if (mounted)
        setState(() => widget.conversation.add(
              const VinciMessage(
                  'Não consegui consultar os dados agora. Tente de novo em instantes.'),
            ));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _toEnd();
      }
    }
  }

  bool _isDraft(VinciMessage message) =>
      message.reviewPhrase != null || message.choices.isNotEmpty;

  void _pause(VinciMessage message) {
    FocusScope.of(context).unfocus();
    setState(() {
      _paused = message;
      _discardChoices();
      widget.conversation.add(VinciMessage(
        'Rascunho pausado. Você pode retomar quando quiser nesta sessão.',
        choices: [
          (
            label: 'Retomar',
            select: (_) async {
              final draft = _paused;
              _paused = null;
              return draft;
            }
          )
        ],
      ));
    });
    _toEnd();
  }

  void _resume() {
    final message = _paused;
    if (message == null) return;
    setState(() {
      _paused = null;
      _discardChoices();
      widget.conversation.add(message);
    });
    _toEnd();
  }

  void _back() {
    if (_steps.isEmpty) return;
    setState(() {
      _discardChoices();
      widget.conversation.add(_steps.removeLast());
    });
    _toEnd();
  }

  void _edit(String prefix) {
    _text.value = TextEditingValue(
        text: prefix,
        selection: TextSelection.collapsed(offset: prefix.length));
    _inputFocus.requestFocus();
  }

  void _discardChoices() {
    final index = widget.conversation.length - 1;
    if (index < 0) return;
    final last = widget.conversation[index];
    if (last.choices.isNotEmpty || last.reviewPhrase != null)
      widget.conversation[index] = VinciMessage(last.text);
  }

  Future<void> _choose(int index, VinciChoice choice) async {
    if (_busy || index != widget.conversation.length - 1) return;
    setState(() => _busy = true);
    try {
      final reply = await choice.select(context);
      if (!mounted || reply == null) return;
      setState(() {
        _steps.add(widget.conversation[index]);
        _discardChoices();
        widget.conversation.addAll([
          VinciMessage(choice.label, fromUser: true),
          reply,
        ]);
      });
      _setMood(VinciMood.replied, settle: true);
    } catch (_) {
      if (mounted)
        setState(() {
          _discardChoices();
          widget.conversation.add(const VinciMessage(
              'Não consegui concluir este passo. Envie a frase novamente para continuar.'));
        });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _toEnd();
      }
    }
  }

  Future<void> _review(int index, String phrase, VinciDraft? draft,
      {bool save = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _reviewing = true;
    });
    try {
      final receipts = save && draft != null
          ? await widget.onSave?.call(draft)
          : await widget.onReview(context, phrase, draft);
      if (!mounted || receipts == null) return;
      _setMood(VinciMood.celebrating, settle: true);
      setState(() {
        _steps.clear();
        _paused = null;
        widget.conversation[index] =
            VinciMessage(widget.conversation[index].text);
        widget.conversation.add(VinciMessage(
          receipts.isEmpty
              ? 'Salvo. Confira em Mês. Não recebi o registro necessário para desfazer com segurança.'
              : 'Lançamento salvo.',
          tab: 1,
          receipts: receipts,
          actionDescription: phrase,
          actionTime: DateTime.now(),
        ));
      });
      if (receipts.isNotEmpty) {
        final position = widget.conversation.length - 1;
        final saved = widget.conversation[position];
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('Lançamento salvo.'),
          action: SnackBarAction(
              label: 'Desfazer', onPressed: () => _undo(position, saved)),
        ));
      }
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Não confirmei a gravação. Confira em Mês ou tente novamente nesta prévia.'),
        ));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _reviewing = false;
        });
        _toEnd();
      }
    }
  }

  Future<void> _undo(int index, VinciMessage message) async {
    if (_busy || widget.conversation[index].receipts.isEmpty) return;
    final count = message.receipts.length;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Desfazer este registro?'),
        content: Text(
            'Vou remover $count lançamento(s) criado(s) nesta ação, se continuarem como estavam ao salvar.\n\n${message.actionDescription}'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Desfazer')),
        ],
      ),
    );
    if (!mounted || confirm != true) return;
    setState(() => _busy = true);
    try {
      final removed = await widget.onUndo(message.receipts);
      if (!mounted) return;
      setState(() {
        widget.conversation[index] = VinciMessage(message.text,
            actionTime: message.actionTime,
            actionDescription: message.actionDescription);
        widget.conversation.add(VinciMessage(
          removed == count
              ? 'Desfeito. Removi $removed lançamento(s).'
              : 'Removi $removed de $count. Os demais foram alterados, removidos ou não estão disponíveis.',
        ));
      });
    } catch (_) {
      if (mounted) _setMood(VinciMood.unsure, settle: true);
      if (mounted)
        setState(() => widget.conversation.add(
              const VinciMessage(
                  'Não consegui confirmar o desfazer. Confira os lançamentos em Mês antes de tentar novamente.'),
            ));
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        _toEnd();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                const Text('Vinci'),
                Text(widget.houseName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium),
              ])),
        ]),
      ),
      body: SafeArea(
        top: false,
        child: Column(children: [
          LayoutBuilder(builder: (context, constraints) {
            final compact = MediaQuery.viewInsetsOf(context).bottom > 0 ||
                constraints.maxWidth < 330;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
              child: Row(children: [
                VinciMascot(
                    mood: _mood,
                    size: compact ? 52 : 104,
                    placeholder: VinciAvatar(size: compact ? 44 : 64)),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(
                          _mood == VinciMood.idle
                              ? 'Como posso ajudar?'
                              : _mood.label,
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 4),
                      Text(monthLabel(widget.month),
                          style: Theme.of(context).textTheme.bodySmall),
                    ])),
              ]),
            );
          }),
          Expanded(
              child: ListView(
            controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            children: [
              if (widget.attention case final attention?)
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: ExpansionTile(
                    key: _attentionKey,
                    controller: _attentionController,
                    leading: const Icon(Icons.notifications_none_rounded),
                    title: const Text('Atenção e Vigia'),
                    subtitle: Text(widget.hasAttention
                        ? 'Há itens para revisar'
                        : 'Contas, saldo e assinaturas'),
                    onExpansionChanged: (open) {
                      if (open) _setMood(VinciMood.alert, settle: true);
                    },
                    children: [attention],
                  ),
                ),
              for (final (index, message) in widget.conversation.indexed)
                Align(
                  alignment: message.fromUser
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Card(
                    color: message.fromUser
                        ? colors.primaryContainer
                        : colors.surfaceContainerLow,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          vertical: 10, horizontal: 12),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!message.fromUser)
                              Text('Vinci',
                                  style:
                                      Theme.of(context).textTheme.labelLarge),
                            Text(message.text,
                                style: TextStyle(
                                  color: message.fromUser
                                      ? colors.onPrimaryContainer
                                      : colors.onSurface,
                                )),
                            if (message.source case final source?)
                              Padding(
                                  padding: const EdgeInsets.only(top: 6),
                                  child: Text(source,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall)),
                            if (message.actionTime case final time?)
                              Text(
                                  'Você · ${dateLabel(time)} às ${TimeOfDay.fromDateTime(time).format(context)}',
                                  style: Theme.of(context).textTheme.bodySmall),
                            if (message.reviewPhrase case final phrase?)
                              if (message.draft case final draft?)
                                _preview(index, phrase, draft)
                              else
                                TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _review(
                                            index, phrase, message.draft),
                                    child: Text(message.needsAmount
                                        ? 'Completar lançamento'
                                        : 'Revisar lançamento')),
                            if (index == widget.conversation.length - 1 &&
                                message.choices.isNotEmpty)
                              Wrap(
                                spacing: 8,
                                children: [
                                  for (final choice in message.choices)
                                    ActionChip(
                                      label: Text(choice.label),
                                      onPressed: _busy
                                          ? null
                                          : () => _choose(index, choice),
                                    ),
                                ],
                              ),
                            if (index == widget.conversation.length - 1 &&
                                _isDraft(message) &&
                                _paused == null)
                              Wrap(children: [
                                if (_steps.isNotEmpty)
                                  TextButton(
                                      onPressed: _busy ? null : _back,
                                      child: const Text('Voltar')),
                                TextButton(
                                    onPressed:
                                        _busy ? null : () => _pause(message),
                                    child: const Text('Cancelar')),
                              ]),
                            if (message.showAttention &&
                                widget.attention != null)
                              TextButton(
                                  onPressed: _busy ? null : _showAttention,
                                  child: const Text('Ver atenção e Vigia')),
                            if (message.tab case final tab?)
                              TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => widget.onNavigate(
                                          tab, message.period),
                                  child: Text(tab == 1
                                      ? 'Ver lançamentos'
                                      : tab == 2
                                          ? 'Ver cartões'
                                          : tab == 3
                                              ? 'Ver metas'
                                              : tab == 5
                                                  ? 'Abrir Ajustes'
                                                  : 'Ver análise')),
                            if (message.receipts.isNotEmpty)
                              TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _undo(index, message),
                                  child: const Text('Desfazer')),
                          ]),
                    ),
                  ),
                ),
            ],
          )),
          if (_busy && !_reviewing) const LinearProgressIndicator(),
          if (widget.suggestions.isNotEmpty &&
              MediaQuery.viewInsetsOf(context).bottom == 0)
            Align(
              alignment: Alignment.centerLeft,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(children: [
                  for (final suggestion in widget.suggestions)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ActionChip(
                        label: Text(suggestion),
                        onPressed: _busy ? null : () => _ask(suggestion),
                      ),
                    ),
                ]),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
            child: Row(children: [
              Expanded(
                  child: TextField(
                controller: _text,
                focusNode: _inputFocus,
                maxLength: 180,
                textInputAction: TextInputAction.send,
                onSubmitted: _ask,
                onChanged: (value) {
                  if (!_busy)
                    _setMood(value.trim().isEmpty
                        ? VinciMood.idle
                        : VinciMood.reading);
                },
                decoration: const InputDecoration(
                    labelText: 'Mensagem para o Vinci',
                    hintText: 'Ex.: mercado 85 hoje',
                    counterText: ''),
              )),
              IconButton(
                  tooltip: 'Enviar mensagem',
                  onPressed: _busy ? null : () => _ask(_text.text),
                  icon: const Icon(Icons.send_rounded)),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _preview(int index, String phrase, VinciDraft draft) {
    final entry = draft.entry;
    final count = entry.installmentCount;
    final total = entry.perInstallment && count != null
        ? entry.amount * count
        : entry.amount;
    final cardMissing =
        entry.payment == QuickPayment.credit && draft.cardName == null;
    final month = monthLabel(draft.period);
    final cents = (total * 100).round();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(draft.cardName == null ? month : 'Fatura de $month',
          style: Theme.of(context).textTheme.bodySmall),
      if (count != null)
        Text(
          cents % count == 0
              ? '$count × ${money(cents ~/ count / 100)}'
              : '$count parcelas de ${money(cents ~/ count / 100)} a ${money((cents ~/ count + 1) / 100)}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      Wrap(spacing: 6, runSpacing: 4, children: [
        ActionChip(label: Text(entry.title), onPressed: () => _edit('Nome: ')),
        ActionChip(
            label: Text(money(total)), onPressed: () => _edit('Não, foi ')),
        ActionChip(
            label: Text(draft.category ?? 'Sem categoria'),
            onPressed: () => _edit('Muda a categoria para ')),
        ActionChip(
            label: Text(draft.dueDate == null
                ? 'Sem vencimento'
                : dateLabel(draft.dueDate)),
            onPressed: () => _edit('Vence dia ')),
        ActionChip(
            label: Text(entry.isIncome
                ? 'Entrada'
                : draft.cardName ??
                    (entry.payment == QuickPayment.credit
                        ? 'Escolher cartão'
                        : entry.payment == QuickPayment.immediate
                            ? 'Pago'
                            : 'Conta pendente')),
            onPressed: () => _edit('Forma: ')),
        if (!entry.isIncome)
          ActionChip(
              label: Text(count == null ? 'À vista' : '$count parcelas'),
              onPressed: () => _edit('Parcelas: ')),
        if (!entry.isIncome)
          ActionChip(
              label: Text(entry.splitEqually ? 'Dividido' : 'Sem divisão'),
              onPressed: () => _edit('Divisão: ')),
        if (!entry.isIncome &&
            entry.payment != QuickPayment.credit &&
            count == null)
          ActionChip(
              label: Text(entry.recurring ? 'Todo mês' : 'Uma vez'),
              onPressed: () => _edit('Repetição: ')),
        ActionChip(
            label: Text(draft.responsible ?? 'Responsável'),
            onPressed: () => _edit('Responsável: ')),
      ]),
      Wrap(children: [
        if (widget.onSave != null)
          FilledButton(
            onPressed: _busy || cardMissing || entry.needsReview
                ? null
                : () => _review(index, phrase, draft, save: true),
            child: const Text('Salvar'),
          ),
        TextButton(
            onPressed: _busy || draft.requestIds.isNotEmpty
                ? null
                : () => _review(index, phrase, draft),
            child: const Text('Editar tudo')),
      ]),
    ]);
  }
}

class VinciAvatar extends StatefulWidget {
  final double size;
  const VinciAvatar({super.key, this.size = 36});

  @override
  State<VinciAvatar> createState() => _VinciAvatarState();
}

class _VinciAvatarState extends State<VinciAvatar> {
  Timer? _timer;
  bool _blink = false;
  bool _allowed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final allowed = TickerMode.of(context) &&
        !MediaQuery.disableAnimationsOf(context) &&
        !MediaQuery.accessibleNavigationOf(context);
    if (allowed == _allowed) return;
    _allowed = allowed;
    _blink = false;
    _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    if (!_allowed) return;
    _timer = Timer(Duration(milliseconds: _blink ? 135 : 5900), () {
      if (!mounted) return;
      setState(() => _blink = !_blink);
      _schedule();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
      child: SizedBox.square(
          dimension: widget.size,
          child: CustomPaint(painter: _VinciOwl(_blink))));
}

class _VinciOwl extends CustomPainter {
  const _VinciOwl(this.blink);
  final bool blink;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 40, size.height / 40);
    const cream = Color(0xfff9ebd2);
    const blue = Color(0xff3763bf);
    const ink = Color(0xff15356e);
    final paint = Paint();
    void circle(double x, double y, double r, Color color) =>
        canvas.drawCircle(Offset(x, y), r, paint..color = color);
    circle(20, 20, 19.5, const Color(0xffdce8fb));
    circle(20, 22, 15, blue);
    circle(14, 22, 7.7, cream);
    circle(26, 22, 7.7, cream);
    canvas.drawOval(const Rect.fromLTWH(8, 4, 24, 9), paint..color = ink);
    circle(18, 4, 2, blue);
    canvas.drawPath(
        Path()
          ..moveTo(17.8, 27)
          ..lineTo(22.2, 27)
          ..lineTo(20, 31)
          ..close(),
        paint..color = const Color(0xffe69c51));
    canvas.drawLine(
        const Offset(19, 22), const Offset(21, 22), paint..color = ink);
    for (final x in [14.0, 26.0]) {
      canvas.drawCircle(
          Offset(x, 22),
          5.6,
          paint
            ..color = ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.8);
      paint.style = PaintingStyle.fill;
      if (blink) {
        canvas.drawLine(
            Offset(x - 2, 22),
            Offset(x + 2, 22),
            paint
              ..color = ink
              ..strokeWidth = 1.6);
      } else {
        circle(x, 22, 2.2, ink);
      }
    }
  }

  @override
  bool shouldRepaint(_VinciOwl oldDelegate) => oldDelegate.blink != blink;
}
