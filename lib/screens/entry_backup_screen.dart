import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/entry_csv.dart';
import '../core/csv_file_io.dart';
import '../core/friendly_error.dart';
import '../models/house.dart';
import '../services/entry_service.dart';

class EntryBackupScreen extends StatefulWidget {
  final House house;
  final Future<void> Function() onChanged;
  const EntryBackupScreen({
    super.key,
    required this.house,
    required this.onChanged,
  });
  @override
  State<EntryBackupScreen> createState() => _EntryBackupScreenState();
}

class _EntryBackupScreenState extends State<EntryBackupScreen> {
  final _text = TextEditingController();
  final _service = EntryService();
  List<Map<String, dynamic>>? _preview;
  Set<String> _existingIds = {};
  bool _busy = false;
  String? _message;
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _export() async {
    setState(() {
      _busy = true;
      _message = null;
      _preview = null;
    });
    try {
      final entries = await _service.getAllEntries(houseId: widget.house.id);
      if (!mounted) return;
      _text.text = exportEntryCsv(entries);
      await downloadCsv(
          'oria-lancamentos-${DateTime.now().toIso8601String().substring(0, 10)}.csv',
          _text.text);
      setState(
        () => _message =
            '${entries.length} lançamentos exportados para arquivo. Guarde-o em local seguro; contém dados privados e identificadores de restauração.',
      );
    } catch (error) {
      if (mounted) setState(() => _message = friendlyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _prepare() async {
    try {
      final rows = importEntryCsv(_text.text, widget.house.id);
      if (rows.isEmpty)
        throw const FormatException('Nenhum lançamento para importar.');
      setState(() {
        _busy = true;
        _message = null;
      });
      final existingIds = await _service.getExistingEntryIds(
        widget.house.id,
        rows.map((row) => row['id'] as String),
      );
      if (!mounted) return;
      setState(() {
        _preview = rows;
        _existingIds = existingIds;
        _message = null;
      });
    } on FormatException catch (error) {
      setState(() {
        _preview = null;
        _message = error.message;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _preview = null;
          _message =
              'Não consegui conferir os IDs deste arquivo. Nenhuma alteração foi feita.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseFile() async {
    try {
      final csv = await pickCsv();
      if (!mounted || csv == null) return;
      setState(() {
        _text.text = csv;
        _preview = null;
        _message = 'Arquivo carregado. Confira antes de importar.';
      });
    } catch (error) {
      if (mounted) setState(() => _message = friendlyError(error));
    }
  }

  Future<void> _restore() async {
    final rows = _preview;
    if (rows == null || _busy) return;
    setState(() => _busy = true);
    try {
      await _service.restoreEntries(widget.house.id, rows);
      await widget.onChanged();
      if (mounted)
        setState(() {
          _preview = null;
          _message =
              'Importação concluída: ${_existingIds.length} atualizados e ${rows.length - _existingIds.length} criados.';
        });
    } catch (error) {
      if (mounted) setState(() => _message = friendlyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Cópia dos lançamentos')),
        body: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            const Text(
              'Baixe um CSV de backup ou selecione um arquivo exportado pelo Ovinci nesta casa. A restauração atualiza lançamentos com o mesmo identificador e preserva os demais.',
            ),
            const SizedBox(height: 8),
            const Text(
              'Inclui lançamentos. Cartões, categorias e porquinhos vinculados precisam continuar existindo nesta casa.',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : _export,
              child: const Text('Exportar todos os lançamentos'),
            ),
            const SizedBox(height: 12),
            FilledButton.tonalIcon(
              onPressed: _busy ? null : _chooseFile,
              icon: const Icon(Icons.upload_file_rounded),
              label: const Text('Selecionar arquivo para restaurar'),
            ),
            const SizedBox(height: 8),
            const Text(
              'O arquivo de restauração contém identificadores internos para localizar os registros. Guarde-o com cuidado; ele não é um relatório para compartilhar.',
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Opções avançadas: colar CSV'),
              children: [
                TextField(
                  controller: _text,
                  minLines: 8,
                  maxLines: 14,
                  enabled: !_busy,
                  onChanged: (_) => setState(() => _preview = null),
                  decoration: const InputDecoration(
                    labelText: 'CSV de restauração',
                    hintText: 'Cole aqui um CSV exportado pelo Ovinci',
                  ),
                ),
                Wrap(
                  spacing: 12,
                  children: [
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () async {
                              await Clipboard.setData(
                                  ClipboardData(text: _text.text));
                              if (mounted)
                                setState(() => _message = 'CSV copiado.');
                            },
                      child: const Text('Copiar CSV'),
                    ),
                    TextButton(
                      onPressed: _busy ? null : _prepare,
                      child: const Text('Conferir importação'),
                    ),
                  ],
                ),
              ],
            ),
            if (_preview != null) ...[
              Text(
                'Em ${widget.house.name}: ${_preview!.length - _existingIds.length} serão criados e ${_existingIds.length} existentes serão substituídos.',
              ),
              ..._preview!.take(5).map(
                    (row) => ListTile(
                      title: Text(row['title']),
                      subtitle: Text(
                        '${row['competence_month']} · ${row['amount']}',
                      ),
                    ),
                  ),
              const Text(
                  'Confira a prévia: registros existentes com o mesmo ID serão sobrescritos; os demais serão criados. Outros lançamentos não serão apagados.'),
              FilledButton(
                onPressed: _busy ? null : _restore,
                child: const Text('Confirmar restauração'),
              ),
            ],
            if (_busy) const LinearProgressIndicator(),
            if (_message != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_message!),
              ),
          ],
        ),
      );
}
