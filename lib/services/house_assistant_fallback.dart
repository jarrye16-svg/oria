import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_service.dart';

class HouseAssistantFallback {
  static const enabled = bool.fromEnvironment('ORIA_ENABLE_ASSISTANT_AI');

  Future<String?> suggest(String houseId, String phrase) async {
    try {
      final response = await supabase.functions.invoke(
        'house-assistant',
        method: HttpMethod.post,
        body: {'houseId': houseId, 'phrase': phrase},
      ).timeout(const Duration(seconds: 12));
      final data = response.data;
      final suggestion = data is Map ? data['phrase'] : null;
      return suggestion is String && suggestion.trim().isNotEmpty
          ? suggestion.trim()
          : null;
    } on FunctionException catch (error) {
      if (error.status == 429) throw const HouseAssistantDailyLimit();
      rethrow;
    }
  }
}

class HouseAssistantDailyLimit implements Exception {
  const HouseAssistantDailyLimit();

  static const message =
      'O assistente chegou ao limite de hoje. Você ainda pode preencher e salvar o lançamento manualmente.';
}
