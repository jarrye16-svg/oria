import '../models/house.dart';
import 'supabase_service.dart';

class HouseService {
  Future<void> transferFamilyAndLeave(
      String houseId, String successorId, String confirmation) async {
    await withTimeout(supabase.rpc('transfer_family_and_leave', params: {
      'p_house_id': houseId,
      'p_successor': successorId,
      'p_confirmation': confirmation,
    }));
  }

  Future<bool> ownsHouse(String houseId) async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return false;
    final house = await withTimeout(
      supabase.from('houses').select('owner_id').eq('id', houseId).single(),
    );
    return house['owner_id'] == userId;
  }

  Future<void> leaveFamily(String houseId) async {
    await withTimeout(supabase.rpc('leave_family', params: {
      'p_house_id': houseId,
    }));
  }

  Future<void> deleteFamily(String houseId, String confirmation) async {
    await withTimeout(supabase.rpc('delete_family', params: {
      'p_house_id': houseId,
      'p_confirmation': confirmation,
    }));
  }

  Future<List<House>> getMyHouses() async {
    final data = await supabase.rpc('get_my_houses');
    final rows = (data as List).cast<dynamic>();
    return rows
        .map((row) => House.fromMap(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  Future<String> createHouseWithDefaults(String name) async {
    // Criar casa não é idempotente: espera mais antes de desistir, para
    // reduzir a chance de a pessoa repetir e acabar com duas casas.
    final data = await withTimeout(
      supabase.rpc(
        'create_house_with_defaults',
        params: {'p_house_name': name.trim()},
      ),
      limit: const Duration(seconds: 30),
    );

    return data as String;
  }

  Future<String> joinHouseWithCode({
    required String houseName,
    required String code,
  }) async {
    final data = await supabase.rpc(
      'join_house_with_code_limited',
      params: {
        'p_house_name': houseName.trim(),
        'p_code': code.trim(),
      },
    );

    if (data is! Map) {
      throw const FormatException('Resposta inválida ao entrar na família.');
    }

    final result = Map<String, dynamic>.from(data);
    if (result['ok'] != true) {
      if (result['code'] == 'rate_limited') {
        throw const JoinHouseRateLimitException();
      }
      throw const JoinHouseInvalidCodeException();
    }

    final houseId = result['house_id'];
    if (houseId is! String || houseId.isEmpty) {
      throw const FormatException('A resposta não informou a família.');
    }
    return houseId;
  }
}

class JoinHouseRateLimitException implements Exception {
  const JoinHouseRateLimitException();
}

class JoinHouseInvalidCodeException implements Exception {
  const JoinHouseInvalidCodeException();
}
