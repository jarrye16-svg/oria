import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

export '../core/write_guard.dart';

SupabaseClient get supabase => Supabase.instance.client;

/// Tempo máximo de espera por uma gravação antes de avisar a pessoa.
///
/// Sem limite, uma conexão ruim (comum no celular) deixava o botão em
/// "Salvando..." por quase um minuto, sem dizer nada.
const oriaRequestTimeout = Duration(seconds: 20);

/// Aplica [oriaRequestTimeout] a uma chamada ao Supabase.
Future<T> withTimeout<T>(Future<T> request, {Duration? limit}) =>
    request.timeout(limit ?? oriaRequestTimeout);

/// Insere [payload] com o id [requestId] gerado no aparelho.
///
/// Se a primeira tentativa chegou ao banco depois do tempo limite, repetir
/// com o mesmo id esbarra na chave primária: isso prova que o registro já
/// foi gravado, então a repetição conta como sucesso e nada é duplicado.
Future<void> insertOnce(
  String table,
  String requestId,
  Map<String, dynamic> payload,
) async {
  try {
    await withTimeout(
      supabase.from(table).insert({...payload, 'id': requestId}),
    );
  } on PostgrestException catch (error) {
    if (isDuplicatePrimaryKey(error)) return;
    rethrow;
  }
}

/// Violação da chave primária (código 23505 em uma restrição `*_pkey`).
bool isDuplicatePrimaryKey(PostgrestException error) =>
    error.code == '23505' && error.message.contains('_pkey');
