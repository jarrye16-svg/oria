import 'dart:async';

import 'write_guard.dart';

const connectionErrorMessage =
    'Não consegui falar com o servidor. Confira sua internet e tente novamente.';

const timeoutErrorMessage =
    'A conexão demorou demais e o Ovinci parou de esperar. '
    'Confira se a alteração já apareceu antes de tentar de novo.';

bool isConnectionError(Object error) {
  if (error is TimeoutException) return true;
  final text = error.toString().toLowerCase();
  return text.contains('failed to fetch') ||
      text.contains('xmlhttprequest') ||
      text.contains('socketexception') ||
      text.contains('clientexception') ||
      text.contains('network') ||
      text.contains('connection');
}

/// Mensagem para uma gravação que falhou. Os formulários usam um id gerado
/// no aparelho, então repetir depois de uma queda não duplica o registro.
String saveErrorMessage(Object error) {
  if (isConnectionError(error)) {
    return 'Não foi salvo: a conexão demorou demais ou caiu. '
        'Confira a internet e toque em Salvar de novo. '
        'Nada será duplicado.';
  }
  return 'Não foi salvo. ${friendlyError(error)}';
}

String friendlyError(Object error) {
  if (error is TimeoutException) return timeoutErrorMessage;
  if (error is NothingChangedException) return error.message;
  final text = error.toString().toLowerCase();
  if (text.contains('oria_plan_required')) {
    return 'O período de teste terminou. Seus dados continuam disponíveis; veja os planos para voltar a editar.';
  }
  if (text.contains('saldo insuficiente'))
    return 'Saldo insuficiente no porquinho para concluir esta alteração.';
  if (text.contains('conciliada'))
    return 'Esta entrada antiga precisa ser conciliada com o porquinho antes de alterar o valor.';
  if (text.contains('expirado') ||
      text.contains('invalido') ||
      text.contains('inválido'))
    return 'Os dados são inválidos ou o convite expirou. Confira e tente novamente.';
  if (text.contains('administrador') ||
      text.contains('sem acesso') ||
      text.contains('permission') ||
      text.contains('permissão'))
    return 'Você não tem permissão para concluir esta ação.';
  if (isConnectionError(error)) return connectionErrorMessage;
  return 'Não consegui concluir agora. Confira sua conexão e tente novamente.';
}
