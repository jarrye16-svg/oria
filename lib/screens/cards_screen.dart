import '../models/invoice_overview.dart';
import '../widgets/card_miniature.dart';
import '../widgets/oria_icon.dart';
import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../core/formatters.dart';
import '../models/entry.dart';
import '../models/house.dart';
import '../models/oria_card.dart';
import '../services/card_service.dart';
import 'card_invoice_detail_screen.dart';

class CardsScreen extends StatefulWidget {
  final House house;
  final DateTime month;
  final bool entriesLoading;
  final String? entriesError;
  final List<Entry> entries;
  final Future<void> Function() onRefresh;
  final Future<void> Function(Entry entry) onEditEntry;
  final Future<bool> Function(String cardId) onAddEntryForCard;

  const CardsScreen({
    super.key,
    required this.house,
    required this.month,
    required this.entriesLoading,
    required this.entriesError,
    required this.entries,
    required this.onRefresh,
    required this.onEditEntry,
    required this.onAddEntryForCard,
  });

  @override
  State<CardsScreen> createState() => _CardsScreenState();
}

class _CardsScreenState extends State<CardsScreen> {
  final _service = CardService();

  bool _loading = true;
  String? _error;
  List<OriaCardModel> _cards = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  int _request = 0;
  @override
  void didUpdateWidget(CardsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.house.id != widget.house.id) {
      _cards = [];
      _load();
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }

    try {
      final cards = await _service.getCards(widget.house.id);
      if (!mounted || request != _request) return;
      setState(() {
        _cards = cards.where((c) => c.houseId == widget.house.id).toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _error = 'Não consegui abrir seus cartões agora.';
      });
    }
  }

  Future<void> _reload() async {
    await _load();
    await widget.onRefresh();
  }

  Future<void> _openForm([OriaCardModel? card]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _CardForm(
        house: widget.house,
        card: card,
        onDelete: card == null ? null : () => _deleteCard(card),
      ),
    );

    if (saved == true) {
      await _reload();
    }
  }

  List<Entry> _cardEntries(String cardId) {
    return widget.entries
        .where((e) =>
            e.cardId == cardId &&
            e.houseId == widget.house.id &&
            e.competenceMonth.year == widget.month.year &&
            e.competenceMonth.month == widget.month.month &&
            e.countsInPlanned)
        .toList()
      ..sort((a, b) {
        final da = a.dueDate ?? a.competenceMonth;
        final db = b.dueDate ?? b.competenceMonth;
        return da.compareTo(db);
      });
  }

  Future<void> _editEntry(Entry entry) async {
    await widget.onEditEntry(entry);
    await _reload();
  }

  Future<void> _openInvoiceDetails(OriaCardModel card) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CardInvoiceDetailScreen(
          card: card,
          month: widget.month,
          entries: _cardEntries(card.id),
          onChanged: _reload,
          onEditEntry: _editEntry,
          onAddEntry: () => widget.onAddEntryForCard(card.id),
        ),
      ),
    );
    await _reload();
  }

  Future<void> _deleteCard(OriaCardModel card) async {
    final totalEntries =
        widget.entries.where((e) => e.cardId == card.id).length;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Apagar cartão?'),
        content: Text(
          totalEntries == 0
              ? 'O cartão "${cardDisplayName(card)}" será removido.'
              : 'O cartão "${cardDisplayName(card)}" será removido. Os lançamentos existentes continuam salvos, mas ficam sem cartão vinculado.',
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
      await _service.deleteCard(card.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Cartão apagado.')),
      );
      await _reload();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Não consegui apagar este cartão agora.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 104),
          children: [
            if (_loading || widget.entriesLoading) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 12),
            ] else if (_error != null || widget.entriesError != null)
              _ErrorCard(
                title: 'Cartões indisponíveis',
                message: _error ?? widget.entriesError!,
                onRetry: _reload,
              )
            else if (!_loading && _cards.isEmpty)
              _EmptyCards(onPressed: () => _openForm())
            else ...[
              _CardsHeader(month: widget.month, onNew: () => _openForm()),
              const SizedBox(height: 10),
              ..._cards.map((card) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: InvoiceTile(
                    card: card,
                    invoice:
                        InvoiceOverview(card, widget.month, widget.entries),
                    onEditCard: () => _openForm(card),
                    onDeleteCard: () => _deleteCard(card),
                    onOpenInvoiceDetails: () => _openInvoiceDetails(card),
                  ),
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}

class _CardsHeader extends StatelessWidget {
  final VoidCallback onNew;
  final DateTime month;
  const _CardsHeader({required this.month, required this.onNew});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                const Text('Cartões',
                    style: TextStyle(
                        color: OriaTheme.text,
                        fontSize: 28,
                        fontWeight: FontWeight.w900)),
                Text(monthLabel(month),
                    style:
                        const TextStyle(color: OriaTheme.muted, fontSize: 16)),
              ])),
          IconButton.filled(
              onPressed: onNew,
              tooltip: 'Novo cartão',
              icon: const Icon(Icons.add_rounded)),
        ]),
      );
}

String cardDisplayName(OriaCardModel card) {
  final name = _cleanCardName(card.name, card.ownerName);
  if (card.ownerName.trim().isEmpty) return name;
  return '$name - ${card.ownerName.trim()}';
}

String _cleanCardName(String name, String ownerName) {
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

class InvoiceTile extends StatelessWidget {
  final OriaCardModel card;
  final InvoiceOverview invoice;
  final VoidCallback onEditCard, onDeleteCard, onOpenInvoiceDetails;

  const InvoiceTile(
      {super.key,
      required this.card,
      required this.invoice,
      required this.onEditCard,
      required this.onDeleteCard,
      required this.onOpenInvoiceDetails});

  @override
  Widget build(BuildContext context) {
    final remaining = invoice.remaining;
    final open = remaining != null && !invoice.settled;
    final headline = invoice.count == 0
        ? 'Sem lançamentos'
        : invoice.settled
            ? 'Fatura paga'
            : invoice.partial
                ? 'Pagamento parcial'
                : money(remaining! / 100);
    final color = invoice.settled
        ? OriaTheme.success
        : invoice.partial
            ? const Color(0xff93510d)
            : OriaTheme.text;

    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: OriaTheme.cardBorder)),
      child: InkWell(
          onTap: onOpenInvoiceDetails,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 12, 14),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                CardMiniature(CardArtwork.resolve(card.bankName, card.name)),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(_cleanCardName(card.name, card.ownerName),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: OriaTheme.text)),
                      Text(
                          card.ownerName.trim().isEmpty
                              ? 'Casa'
                              : card.ownerName.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: OriaTheme.muted)),
                    ])),
                PopupMenuButton<String>(
                    tooltip: 'Opções do cartão',
                    onSelected: (item) =>
                        item == 'edit' ? onEditCard() : onDeleteCard(),
                    itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Editar')),
                          PopupMenuItem(value: 'delete', child: Text('Apagar')),
                        ]),
              ]),
              const Divider(height: 18),
              if (open)
                const Text('Falta pagar',
                    style: TextStyle(color: OriaTheme.muted)),
              Wrap(
                  spacing: 16,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(headline,
                        style: TextStyle(
                            fontSize: open ? 24 : 18,
                            fontWeight: FontWeight.w800,
                            color: color)),
                    if (!invoice.settled && invoice.count > 0)
                      Text(invoice.dueLabel,
                          style: const TextStyle(
                              fontSize: 13, color: OriaTheme.blueDark)),
                  ]),
              const SizedBox(height: 4),
              Row(children: [
                Expanded(
                    child: Text(
                        invoice.count == 0
                            ? 'Abrir fatura'
                            : 'Total da fatura: ${money(invoice.totalCents / 100)}',
                        style: const TextStyle(
                            color: OriaTheme.muted, fontSize: 13))),
                const Icon(Icons.chevron_right_rounded,
                    color: OriaTheme.muted,
                    size: 20,
                    semanticLabel: 'Ver fatura'),
              ]),
            ]),
          )),
    );
  }
}

class _EmptyCards extends StatelessWidget {
  final VoidCallback onPressed;

  const _EmptyCards({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const OriaIcon(OriaGlyph.cards, color: OriaTheme.blue, size: 30),
          const SizedBox(height: 14),
          const Text(
            'Nenhum cartão cadastrado',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          const Text(
            'Cadastre o primeiro cartão para lançar faturas e acompanhar os valores do mês.',
            style: TextStyle(
                color: OriaTheme.muted,
                fontWeight: FontWeight.w600,
                height: 1.4),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: onPressed,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Cadastrar primeiro cartão'),
          ),
        ],
      ),
    );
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
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Text(message,
              style: const TextStyle(
                  color: OriaTheme.muted,
                  fontWeight: FontWeight.w600,
                  height: 1.4)),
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

class _CardForm extends StatefulWidget {
  final House house;
  final OriaCardModel? card;
  final Future<void> Function()? onDelete;

  const _CardForm({required this.house, this.card, this.onDelete});

  @override
  State<_CardForm> createState() => _CardFormState();
}

class _CardFormState extends State<_CardForm> {
  final _service = CardService();
  final _name = TextEditingController();
  final _issuer = TextEditingController();
  final _owner = TextEditingController();
  final _closing = TextEditingController();
  final _due = TextEditingController();
  final _limit = TextEditingController();
  bool _saving = false;
  bool _deleting = false;

  @override
  void initState() {
    super.initState();
    final c = widget.card;
    _name.text = c?.name ?? '';
    _issuer.text = c?.bankName ?? '';
    _owner.text = c?.ownerName ?? '';
    _closing.text = c?.closingDay?.toString() ?? '';
    _due.text = c?.dueDay?.toString() ?? '';
    _limit.text =
        c?.limitAmount == null ? '' : formatMoneyInputValue(c!.limitAmount!);
  }

  @override
  void dispose() {
    _name.dispose();
    _owner.dispose();
    _issuer.dispose();
    _closing.dispose();
    _due.dispose();
    _limit.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_issuer.text.trim().runes.length > 80) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Use até 80 caracteres no nome do banco.')),
      );
      return;
    }
    if (_name.text.trim().length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Informe o nome do cartão.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      await _service.upsertCard(
        id: widget.card?.id,
        houseId: widget.house.id,
        name: _name.text,
        ownerName: _owner.text,
        bankName: _issuer.text,
        closingDay: int.tryParse(_closing.text),
        dueDay: int.tryParse(_due.text),
        limitAmount:
            _limit.text.trim().isEmpty ? null : parseMoney(_limit.text),
      );
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    if (widget.onDelete == null) return;
    setState(() => _deleting = true);
    try {
      await widget.onDelete!();
      if (mounted) Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _deleting = false);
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
                widget.card == null ? 'Novo cartão' : 'Editar cartão',
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Nome do cartão',
                  hintText: 'Ex.: Inter, Nubank, Neon, Visa',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _issuer,
                decoration: const InputDecoration(
                    labelText: 'Banco emissor (opcional)',
                    hintText: 'Ex.: Nubank, Neon, Inter'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _owner,
                decoration: const InputDecoration(
                  labelText: 'Dono do cartão',
                  hintText: 'Ex.: Jarrye, Thaissa, Casa',
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _closing,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Fecha dia'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _due,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Vence dia'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _limit,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Limite opcional',
                  prefixText: 'R\$ ',
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: (_saving || _deleting) ? null : _save,
                child: Text(_saving ? 'Salvando...' : 'Salvar cartão'),
              ),
              if (widget.card != null) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: (_saving || _deleting) ? null : _delete,
                  style: OutlinedButton.styleFrom(
                      foregroundColor: OriaTheme.danger),
                  icon: const Icon(Icons.delete_outline_rounded),
                  label: Text(_deleting ? 'Apagando...' : 'Apagar cartão'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
