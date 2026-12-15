import '../core/formatters.dart';
import '../core/recurrence_id.dart';
import '../core/status.dart';
import '../models/entry.dart';
import '../models/entry_group.dart';
import 'supabase_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef EntryWriteReceipt = ({String id, String updatedAt});

class EntryService {
  static const assistantBackendEnabled =
      bool.fromEnvironment('ORIA_ENABLE_HOUSE_ASSISTANT_DB');

  Future<String?> ensureAssistantExpenseGroup(
      String houseId, String name) async {
    final data = await withTimeout(supabase.rpc(
        'ensure_assistant_expense_group',
        params: {'p_house_id': houseId, 'p_name': name}));
    return data as String?;
  }

  Future<DateTime?> getSharedReportMonth(String houseId) async {
    final row = await withTimeout(supabase
        .from('house_shared_report_months')
        .select('report_month')
        .eq('house_id', houseId)
        .maybeSingle());
    final value = row?['report_month'];
    return value is String ? DateTime.tryParse(value) : null;
  }

  Future<void> shareReportMonth(String houseId, DateTime month) async {
    await withTimeout(supabase.from('house_shared_report_months').upsert({
      'house_id': houseId,
      'report_month': isoDate(monthStart(month)),
    }));
  }

  Future<Set<String>> getExistingEntryIds(
    String houseId,
    Iterable<String> ids,
  ) async {
    final requested = ids.toList();
    final found = <String>{};
    for (var start = 0; start < requested.length; start += 200) {
      final batch = requested.skip(start).take(200).toList();
      final rows = await supabase
          .from('entries')
          .select('id')
          .eq('house_id', houseId)
          .inFilter('id', batch);
      found.addAll(rows.map((row) => '${row['id']}'));
    }
    return found;
  }

  Future<int> getGroupUsageCount(String groupId) async {
    final response = await supabase
        .from('entries')
        .select('id')
        .eq('group_id', groupId)
        .count(CountOption.exact);
    return response.count;
  }

  Future<void> restoreEntries(
    String houseId,
    List<Map<String, dynamic>> rows,
  ) async {
    await supabase.rpc(
      'restore_entries',
      params: {'p_house_id': houseId, 'p_rows': rows},
    );
  }

  Future<List<EntryGroup>> getGroups(String houseId) async {
    final data = await supabase
        .from('entry_groups')
        .select()
        .eq('house_id', houseId)
        .order('sort_order', ascending: true);

    return (data as List)
        .map((row) => EntryGroup.fromMap(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  Future<EntryGroup> createGroup({
    required String houseId,
    required String name,
    required String kind,
  }) async {
    final data = await withTimeout(supabase
        .from('entry_groups')
        .insert({
          'house_id': houseId,
          'name': name.trim(),
          'kind': kind,
          'color': '#1D4ED8',
          'sort_order': 999,
          'is_default': false,
        })
        .select()
        .single());

    return EntryGroup.fromMap(Map<String, dynamic>.from(data as Map));
  }

  Future<EntryGroup> updateGroup({
    required String id,
    required String name,
  }) async {
    final data = await supabase
        .from('entry_groups')
        .update({'name': name.trim()})
        .eq('id', id)
        .select()
        .single();

    return EntryGroup.fromMap(Map<String, dynamic>.from(data as Map));
  }

  Future<void> deleteGroup(String id) async {
    await supabase.from('entry_groups').delete().eq('id', id);
  }

  Future<List<Entry>> getEntries({
    required String houseId,
    required DateTime month,
  }) async {
    return _readEntries(houseId, month: month);
  }

  Future<List<Entry>> getAllEntries({required String houseId}) async {
    return _readEntries(houseId);
  }

  Future<List<Entry>> getReportEntries(String houseId, DateTime month) {
    return _readEntries(houseId,
        start: DateTime(month.year, month.month - 5),
        end: DateTime(month.year, month.month + 1));
  }

  Future<List<Entry>> getOverdueCandidates(String houseId, DateTime today) =>
      _readEntries(houseId, overdueOn: today);

  Future<List<Entry>> _readEntries(String houseId,
      {DateTime? month,
      DateTime? start,
      DateTime? end,
      DateTime? overdueOn}) async {
    final entries = <Entry>[];
    while (true) {
      var query = supabase.from('entries').select().eq('house_id', houseId);
      if (month != null)
        query = query.eq('competence_month', isoDate(monthStart(month)));
      if (start != null && end != null) {
        query = query
            .gte('competence_month', isoDate(start))
            .lt('competence_month', isoDate(end));
      }
      if (overdueOn != null) {
        query = query
            .eq('type', 'expense')
            .not('status', 'in', '(paid,ignored,canceled)')
            .or('due_date.lt.${isoDate(overdueOn)},'
                'and(card_id.not.is.null,due_date.is.null,'
                'competence_month.lte.${isoDate(monthStart(overdueOn))})');
      }
      final rows = await query
          .order('competence_month', ascending: false)
          .order('type', ascending: false)
          .order('due_date')
          .order('title')
          .order('id')
          .range(entries.length, entries.length + 199);
      if (rows.isEmpty) break;
      entries.addAll(
        rows.map((row) => Entry.fromMap(Map<String, dynamic>.from(row))),
      );
    }
    return entries;
  }

  Future<void> upsertEntry({
    String? requestId,
    String? id,
    required String houseId,
    required String? groupId,
    required String title,
    required double amount,
    required String type,
    required String status,
    required DateTime competenceMonth,
    required DateTime? dueDate,
    required String? responsible,
    required String? notes,
    required bool isRecurring,
    String? mode,
    String? cardId,
    String? goalId,
    void Function(List<EntryWriteReceipt>)? onCreated,
  }) async {
    if (!amount.isFinite || amount <= 0 || amount > 9999999999.99) {
      throw ArgumentError(
        'Informe um valor positivo de até R\$ 9.999.999.999,99.',
      );
    }
    final payload = <String, dynamic>{
      'house_id': houseId,
      'group_id': groupId,
      'title': title.trim(),
      'amount': amount,
      'type': type,
      'status': status,
      'competence_month': isoDate(monthStart(competenceMonth)),
      'due_date': dueDate == null ? null : isoDate(dueDate),
      'responsible':
          responsible?.trim().isEmpty ?? true ? null : responsible!.trim(),
      'notes': notes?.trim().isEmpty ?? true ? null : notes!.trim(),
      'is_recurring': isRecurring,
      'mode': mode,
      'card_id': cardId,
      'goal_id': goalId,
    };

    if (id == null) {
      payload['paid_at'] =
          status == 'paid' ? DateTime.now().toUtc().toIso8601String() : null;
      if (requestId != null) payload['id'] = requestId;
      await _writeNewEntries(payload, onCreated);
    } else {
      final rows = await withTimeout(
        supabase.from('entries').update(payload).eq('id', id).select('id'),
      );
      ensureChanged(rows, _missingEntryMessage);
    }
  }

  Future<void> _writeNewEntries(
      Object payload, void Function(List<EntryWriteReceipt>)? onCreated) async {
    final query = supabase.from('entries').upsert(
          payload,
          ignoreDuplicates: onCreated != null,
        );
    if (onCreated == null) {
      await withTimeout(query);
      return;
    }
    final rows = await withTimeout(query.select('id,updated_at'));
    onCreated([
      for (final row in rows)
        if (row['id'] is String && row['updated_at'] is String)
          (id: row['id'] as String, updatedAt: row['updated_at'] as String),
    ]);
  }

  Future<int> undoVinciEntries(
      String houseId, List<EntryWriteReceipt> receipts) async {
    final author = supabase.auth.currentUser;
    if (author == null) return 0;
    final idsByVersion = <String, List<String>>{};
    for (final receipt in receipts) {
      (idsByVersion[receipt.updatedAt] ??= []).add(receipt.id);
    }
    var removed = 0;
    for (final version in idsByVersion.entries) {
      final rows = await withTimeout(supabase
          .from('entries')
          .delete()
          .eq('house_id', houseId)
          .eq('created_by', author.id)
          .inFilter('id', version.value)
          .eq('updated_at', version.key)
          .select('id'));
      removed += rows.length;
    }
    return removed;
  }

  static const _missingEntryMessage =
      'Este lançamento não existe mais (talvez alguém da casa tenha apagado). '
      'Atualize a lista.';

  Future<void> createInstallments({
    required List<String> requestIds,
    required String houseId,
    required String? groupId,
    required String title,
    required double installmentAmount,
    required int count,
    required DateTime competenceMonth,
    required DateTime? dueDate,
    required String? notes,
    required String mode,
    String? cardId,
    String? responsible,
    int remainderCents = 0,
    void Function(List<EntryWriteReceipt>)? onCreated,
  }) async {
    if (remainderCents < 0 || remainderCents >= count) {
      throw ArgumentError('Ajuste inválido no total das parcelas.');
    }
    if (count < 2 || count > 60 || requestIds.length != count) {
      throw ArgumentError('Informe de 2 a 60 parcelas.');
    }
    if (!installmentAmount.isFinite ||
        installmentAmount <= 0 ||
        installmentAmount > 9999999999.99) {
      throw ArgumentError('Informe um valor válido para cada parcela.');
    }

    final startMonth = monthStart(competenceMonth);
    final payloads = List<Map<String, dynamic>>.generate(count, (index) {
      final installmentMonth = DateTime(
        startMonth.year,
        startMonth.month + index,
        1,
      );
      final installmentDueMonth = dueDate == null
          ? null
          : DateTime(dueDate.year, dueDate.month + index, 1);
      final installmentDueDate = installmentDueMonth == null
          ? null
          : _sameDayInMonth(dueDate, installmentDueMonth);

      return {
        'id': requestIds[index],
        'house_id': houseId,
        'group_id': groupId,
        'title': '${title.trim()} (${index + 1}/$count)',
        'installment_series_id': requestIds.first,
        'amount': ((installmentAmount * 100).round() +
                (index < remainderCents ? 1 : 0)) /
            100,
        'type': 'expense',
        'status': 'pending',
        'competence_month': isoDate(installmentMonth),
        'due_date':
            installmentDueDate == null ? null : isoDate(installmentDueDate),
        'responsible': responsible,
        'notes': notes?.trim().isEmpty ?? true ? null : notes!.trim(),
        'is_recurring': false,
        'mode': mode,
        'card_id': cardId,
        'goal_id': null,
        'paid_at': null,
        'paid_by': null,
      };
    });

    await _writeNewEntries(payloads, onCreated);
  }

  DateTime? _sameDayInMonth(DateTime? date, DateTime month) {
    if (date == null) return null;
    final lastDay = DateTime(month.year, month.month + 1, 0).day;
    final day = date.day > lastDay ? lastDay : date.day;
    return DateTime(month.year, month.month, day);
  }

  Future<void> setEntryPaid(Entry entry, bool paid) async {
    final rows = await withTimeout(
      supabase
          .from('entries')
          .update({
            'status': paid ? 'paid' : 'pending',
            'paid_at': paid ? DateTime.now().toUtc().toIso8601String() : null,
            'paid_by': paid ? supabase.auth.currentUser?.id : null,
          })
          .eq('id', entry.id)
          .select('id'),
    );
    ensureChanged(rows, _missingEntryMessage);
  }

  Future<void> setEntriesPaid(List<Entry> entries, bool paid) async {
    if (entries.isEmpty) return;
    final houses = entries.map((entry) => entry.houseId).toSet();
    if (houses.length != 1) throw ArgumentError('Selecione uma única casa.');
    await withTimeout(supabase.rpc(
      'set_entries_paid',
      params: {
        'p_house_id': houses.single,
        'p_ids': entries.map((entry) => entry.id).toList(),
        'p_paid': paid,
      },
    ));
  }

  DateTime _sameDayNextMonth(DateTime? date, DateTime nextMonth) {
    if (date == null) return nextMonth;

    final lastDay = DateTime(nextMonth.year, nextMonth.month + 1, 0).day;
    final day = date.day > lastDay ? lastDay : date.day;
    return DateTime(nextMonth.year, nextMonth.month, day);
  }

  String _recurrenceKey(Entry entry) {
    return [
      entry.title.trim().toLowerCase(),
      entry.type,
      entry.responsible ?? '',
      entry.mode ?? '',
      entry.cardId ?? '',
      entry.goalId ?? '',
      entry.groupId ?? '',
    ].join('|');
  }

  /// O mesmo lançamento recorrente sempre recebe o mesmo ID no próximo mês.
  /// Assim, dois celulares abrindo a casa ao mesmo tempo não criam duplicatas.
  /// Mostra exatamente os lançamentos recorrentes que ainda não existem no
  /// mês seguinte. A consulta é somente leitura.
  Future<List<Entry>> previewNextMonth({
    required String houseId,
    required DateTime currentMonth,
    String? sourceEntryId,
  }) async {
    final sourceMonth = monthStart(currentMonth);
    final targetMonth = nextMonth(sourceMonth);
    final sourceEntries = await getEntries(
      houseId: houseId,
      month: sourceMonth,
    );
    final targetEntries = await getEntries(
      houseId: houseId,
      month: targetMonth,
    );
    final existing = targetEntries.map(_recurrenceKey).toSet();
    final preview = <Entry>[];

    for (final entry in sourceEntries) {
      if (sourceEntryId != null && entry.id != sourceEntryId) continue;
      if (!entry.isRecurring || !entry.countsInPlanned) continue;
      // Compras de cartão e parcelas já lançadas não são recorrência.
      if (entry.isExpense &&
          (entry.cardId != null || entry.mode == EntryMode.cardInvoice)) {
        continue;
      }
      if (existing.add(_recurrenceKey(entry))) preview.add(entry);
    }
    return preview;
  }

  Future<int> generateNextMonth({
    required String houseId,
    required DateTime currentMonth,
    String? sourceEntryId,
  }) async {
    final sourceMonth = monthStart(currentMonth);
    final targetMonth = nextMonth(sourceMonth);

    final entries = await previewNextMonth(
      houseId: houseId,
      currentMonth: currentMonth,
      sourceEntryId: sourceEntryId,
    );
    final payloads = entries.map((entry) {
      return {
        'id': recurrenceEntryId(
          houseId: houseId,
          sourceEntryId: entry.id,
          targetMonth: isoDate(targetMonth),
        ),
        'house_id': houseId,
        'group_id': entry.groupId,
        'title': entry.title.trim(),
        'amount': entry.amount,
        'type': entry.type,
        'status': 'pending',
        'competence_month': isoDate(targetMonth),
        'due_date': entry.dueDate == null
            ? null
            : isoDate(_sameDayNextMonth(entry.dueDate, targetMonth)),
        'responsible': entry.responsible,
        'notes': entry.notes,
        'is_recurring': true,
        'mode': entry.mode,
        'card_id': entry.cardId,
        'goal_id': entry.goalId,
      };
    }).toList();

    if (payloads.isEmpty) return 0;

    await withTimeout(
      supabase.from('entries').upsert(payloads, ignoreDuplicates: true),
    );
    return payloads.length;
  }

  Future<void> updateEntryNotes({
    required String id,
    required String? notes,
  }) async {
    final rows = await withTimeout(
      supabase
          .from('entries')
          .update({
            'notes': notes?.trim().isEmpty ?? true ? null : notes!.trim(),
          })
          .eq('id', id)
          .select('id'),
    );
    ensureChanged(rows, _missingEntryMessage);
  }

  /// [requestId] é gerado no aparelho: repetir a cópia depois de um tempo
  /// esgotado não cria um segundo lançamento no mês seguinte.
  Future<void> duplicateEntryToNextMonth(
    Entry entry, {
    required String requestId,
  }) async {
    final sourceMonth = monthStart(entry.competenceMonth);
    final targetMonth = nextMonth(sourceMonth);
    final targetDueDate = entry.dueDate == null
        ? null
        : _sameDayNextMonth(entry.dueDate, targetMonth);

    await insertOnce('entries', requestId, {
      'house_id': entry.houseId,
      'group_id': entry.groupId,
      'title': entry.title.trim(),
      'amount': entry.amount,
      'type': entry.type,
      'status': 'pending',
      'competence_month': isoDate(targetMonth),
      'due_date': targetDueDate == null ? null : isoDate(targetDueDate),
      'responsible': entry.responsible,
      'notes': entry.notes,
      'is_recurring': entry.isRecurring,
      'mode': entry.mode,
      'card_id': entry.cardId,
      'goal_id': entry.goalId,
      'paid_at': null,
      'paid_by': null,
    });
  }

  /// Apaga e confirma que a linha saiu do banco. Se nenhuma linha foi
  /// apagada, lança [NothingChangedException] em vez de fingir sucesso.
  Future<void> deleteEntry(String id) async {
    final rows = await withTimeout(
      supabase.from('entries').delete().eq('id', id).select('id'),
    );
    ensureChanged(
      rows,
      'Este lançamento já não existia. Atualize a lista para ver a situação atual.',
    );
  }

  Future<List<Entry>> getInstallmentSeries(Entry entry) async {
    final seriesId = entry.installmentSeriesId;
    if (seriesId == null) return [];
    final rows = await withTimeout(supabase
        .from('entries')
        .select()
        .eq('house_id', entry.houseId)
        .eq('installment_series_id', seriesId)
        .order('competence_month'));
    return rows
        .map((row) => Entry.fromMap(Map<String, dynamic>.from(row)))
        .toList();
  }

  Future<int> deleteInstallmentSeries(
      Entry entry, List<Entry> confirmed) async {
    final seriesId = entry.installmentSeriesId;
    if (seriesId == null || confirmed.isEmpty) return 0;
    final ids = confirmed.map((row) => row.id).toList();
    final rows = await withTimeout(supabase
        .from('entries')
        .delete()
        .eq('house_id', entry.houseId)
        .eq('installment_series_id', seriesId)
        .inFilter('id', ids)
        .select('id'));
    ensureChanged(rows, _missingEntryMessage);
    return rows.length;
  }
}
