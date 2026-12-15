import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../core/formatters.dart';
import '../core/friendly_error.dart';
import '../core/request_id.dart';
import '../core/status.dart';
import '../models/entry.dart';
import '../services/entry_service.dart';
import 'confirm_entry_deletion.dart';

class EntryTile extends StatefulWidget {
  final Entry entry;
  final Future<void> Function() onChanged;
  final VoidCallback onTap;

  const EntryTile({
    super.key,
    required this.entry,
    required this.onChanged,
    required this.onTap,
  });

  @override
  State<EntryTile> createState() => _EntryTileState();
}

class _EntryTileState extends State<EntryTile> {
  final _service = EntryService();

  late bool _paid;
  bool _saving = false;

  /// Mesma cópia enquanto não der certo: repetir depois de uma queda não
  /// cria dois lançamentos no mês seguinte.
  String _copyRequestId = newRequestId();

  @override
  void initState() {
    super.initState();
    _paid = widget.entry.isPaid;
  }

  @override
  void didUpdateWidget(covariant EntryTile oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.entry.id != widget.entry.id ||
        oldWidget.entry.status != widget.entry.status) {
      _paid = widget.entry.isPaid;
    }
  }

  Future<void> _toggle(bool? value, {bool confirm = false}) async {
    final next = value ?? false;
    final previous = _paid;
    final messenger = ScaffoldMessenger.of(context);

    setState(() {
      _paid = next;
      _saving = true;
    });

    try {
      await _service.setEntryPaid(widget.entry, next);
      // Pelo menu, a mudança não é visível onde a pessoa tocou: confirma.
      if (confirm) {
        messenger.showSnackBar(
          SnackBar(
            content:
                Text(next ? 'Marcado como pago.' : 'Marcado como pendente.'),
          ),
        );
      }
      await widget.onChanged();
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text('Não foi atualizado. ${friendlyError(error)}')),
      );
      if (mounted) setState(() => _paid = previous);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _duplicateNextMonth() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);

    try {
      await _service.duplicateEntryToNextMonth(
        widget.entry,
        requestId: _copyRequestId,
      );
      _copyRequestId = newRequestId();
      messenger.showSnackBar(
        const SnackBar(content: Text('Lançamento copiado para o próximo mês.')),
      );
      await widget.onChanged();
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Não foi copiado. ${friendlyError(error)}'),
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _deleteEntry() async {
    if (_saving) return;
    final entry = widget.entry;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    try {
      final deleted = await confirmEntryDeletion(context, entry, _service);
      if (deleted == null || !mounted) return;

      messenger.showSnackBar(SnackBar(
        content: Text(deleted == 1
            ? 'Lançamento excluído.'
            : '$deleted parcelas excluídas.'),
      ));
      await widget.onChanged();
    } catch (error) {
      messenger.showSnackBar(
          SnackBar(content: Text('Não foi excluído. ${friendlyError(error)}')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openAction(String value) async {
    if (_saving) return;

    switch (value) {
      case 'edit':
        widget.onTap();
        break;
      case 'paid':
        await _toggle(true, confirm: true);
        break;
      case 'pending':
        await _toggle(false, confirm: true);
        break;
      case 'duplicate':
        await _duplicateNextMonth();
        break;
      case 'delete':
        await _deleteEntry();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _paid
        ? EntryStatus.paid
        : widget.entry.isPaid
            ? EntryStatus.pending
            : widget.entry.status;
    final received = _paid && widget.entry.isIncome;
    final color =
        _paid && !received ? OriaTheme.blue : EntryStatus.color(status);
    final notes = widget.entry.notes?.trim();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: received ? OriaTheme.paidSurface : OriaTheme.soft,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
            color: received ? OriaTheme.successBorder : OriaTheme.cardBorder),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 300;
              final details = _entryDetails(notes);
              final amountAndStatus = _amountAndStatus(status, color);
              final actions = PopupMenuButton<String>(
                enabled: !_saving,
                tooltip: 'Ações',
                icon: Icon(Icons.more_vert_rounded, color: OriaTheme.muted),
                color: OriaTheme.surface,
                surfaceTintColor: OriaTheme.surface,
                onSelected: _openAction,
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'edit',
                    child: _ActionMenuItem(
                      icon: Icons.edit_rounded,
                      label: 'Editar',
                    ),
                  ),
                  PopupMenuItem(
                    value: _paid ? 'pending' : 'paid',
                    child: _ActionMenuItem(
                      icon: _paid
                          ? Icons.undo_rounded
                          : Icons.check_circle_rounded,
                      label: _paid ? 'Marcar pendente' : 'Marcar pago',
                      color: _paid ? OriaTheme.blue : OriaTheme.success,
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'duplicate',
                    child: _ActionMenuItem(
                      icon: Icons.copy_rounded,
                      label: 'Copiar para o próximo mês',
                    ),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem(
                    value: 'delete',
                    child: _ActionMenuItem(
                      icon: Icons.delete_outline_rounded,
                      label: 'Apagar',
                      color: OriaTheme.danger,
                    ),
                  ),
                ],
              );

              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Checkbox.adaptive(
                          value: _paid,
                          visualDensity: VisualDensity.compact,
                          onChanged: _saving ? null : _toggle,
                        ),
                        const SizedBox(width: 4),
                        Expanded(child: details),
                        actions,
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(left: 44, top: 8),
                      child: amountAndStatus,
                    ),
                  ],
                );
              }

              return Row(
                children: [
                  Checkbox.adaptive(
                    value: _paid,
                    onChanged: _saving ? null : _toggle,
                  ),
                  const SizedBox(width: 2),
                  Expanded(child: details),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        money(widget.entry.amount),
                        style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: widget.entry.isIncome
                              ? OriaTheme.success
                              : OriaTheme.text,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _statusChip(status, color),
                    ],
                  ),
                  const SizedBox(width: 2),
                  actions,
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _entryDetails(String? notes) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.entry.title,
            style: TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 15,
              // Sem risco no nome: riscado parecia "apagado".
              // O fundo verde e a etiqueta "Pago" já indicam o status.
              color: _paid ? OriaTheme.muted : OriaTheme.text,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            dateLabel(widget.entry.dueDate),
            style: TextStyle(
              color: OriaTheme.muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (notes != null && notes.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              notes.split('\n').take(2).join(' • '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: OriaTheme.muted,
                fontSize: 12,
                height: 1.25,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      );

  Widget _amountAndStatus(String status, Color color) => Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            money(widget.entry.amount),
            style: TextStyle(
              fontWeight: FontWeight.w900,
              color: widget.entry.isIncome ? OriaTheme.success : OriaTheme.text,
            ),
          ),
          _statusChip(status, color),
        ],
      );

  Widget _statusChip(String status, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
                widget.entry.isIncome
                    ? Icons.south_west_rounded
                    : status == EntryStatus.paid
                        ? Icons.verified_outlined
                        : Icons.schedule_rounded,
                size: 12,
                color: color),
            const SizedBox(width: 4),
            Text(
                status == EntryStatus.paid
                    ? (widget.entry.isIncome ? 'Recebido' : 'Pago')
                    : EntryStatus.label(status),
                style: TextStyle(
                    color: color, fontWeight: FontWeight.w800, fontSize: 11)),
          ],
        ),
      );
}

class _ActionMenuItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;

  const _ActionMenuItem({
    required this.icon,
    required this.label,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final itemColor = color ?? OriaTheme.text;

    return Row(
      children: [
        Icon(icon, size: 20, color: itemColor),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: itemColor, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}
