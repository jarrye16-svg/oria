import 'package:flutter/material.dart';

import '../core/formatters.dart';
import '../models/entry.dart';
import '../services/entry_service.dart';

/// Returns the number removed, or null when the user cancels.
Future<int?> confirmEntryDeletion(
  BuildContext context,
  Entry entry,
  EntryService service,
) async {
  final installments = entry.installmentSeriesId == null
      ? const <Entry>[]
      : await service.getInstallmentSeries(entry);
  if (!context.mounted) return null;
  final hasSeries = installments.length > 1;
  final months = installments.map((e) => monthLabel(e.competenceMonth)).toSet();
  final entireSeries = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(hasSeries ? 'Excluir parcelas?' : 'Excluir lançamento?'),
      content: Text(hasSeries
          ? 'Apague só a parcela de ${monthLabel(entry.competenceMonth)} ou as ${installments.length} parcelas da série. Meses: ${months.join(', ')}.'
          : 'Isso vai remover "${entry.title}" deste mês.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(hasSeries ? 'Só esta parcela' : 'Apagar'),
        ),
        if (hasSeries)
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Todas as parcelas'),
          ),
      ],
    ),
  );
  if (entireSeries == null || !context.mounted) return null;
  if (entireSeries) return service.deleteInstallmentSeries(entry, installments);
  await service.deleteEntry(entry.id);
  return 1;
}
