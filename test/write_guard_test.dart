import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:oria/core/friendly_error.dart';
import 'package:oria/core/write_guard.dart';

void main() {
  group('ensureChanged', () {
    test('aceita quando o banco devolveu a linha alterada', () {
      expect(
        () => ensureChanged([
          {'id': 'a'},
        ], 'nada'),
        returnsNormally,
      );
    });

    test('lança quando nenhuma linha foi alterada ou apagada', () {
      expect(
        () => ensureChanged(const [], 'Não existe mais.'),
        throwsA(
          isA<NothingChangedException>().having(
            (e) => e.message,
            'message',
            'Não existe mais.',
          ),
        ),
      );
      expect(
        () => ensureChanged(null, 'x'),
        throwsA(isA<NothingChangedException>()),
      );
    });
  });

  group('friendlyError', () {
    test('tempo esgotado pede para conferir antes de repetir', () {
      expect(friendlyError(TimeoutException('lento')), timeoutErrorMessage);
    });

    test('nada alterado mostra o motivo, não erro de conexão', () {
      expect(
        friendlyError(const NothingChangedException('Só o administrador.')),
        'Só o administrador.',
      );
    });

    test('falha de rede vira mensagem de conexão', () {
      expect(
        friendlyError(Exception('ClientException: Failed to fetch')),
        connectionErrorMessage,
      );
      expect(isConnectionError(TimeoutException('x')), isTrue);
      expect(isConnectionError(Exception('saldo insuficiente')), isFalse);
    });

    test('mensagens de regra continuam com prioridade', () {
      expect(
        friendlyError(Exception('Saldo insuficiente no porquinho')),
        contains('Saldo insuficiente'),
      );
      expect(
        friendlyError(Exception('permission denied for table entries')),
        contains('permissão'),
      );
    });
  });
}
