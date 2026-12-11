/// A gravação chegou ao banco, mas nenhuma linha foi alterada
/// (o registro já tinha sido apagado ou não é acessível).
class NothingChangedException implements Exception {
  final String message;
  const NothingChangedException(this.message);

  @override
  String toString() => message;
}

/// Confere o retorno de `.select('id')` depois de update/delete:
/// sem linhas, nada foi gravado e a tela não pode dizer que deu certo.
void ensureChanged(Object? rows, String message) {
  if (rows is List && rows.isNotEmpty) return;
  throw NothingChangedException(message);
}
