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
