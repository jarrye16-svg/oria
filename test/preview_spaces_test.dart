import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:oria/core/preview_config.dart';
import 'package:oria/preview/demo_data.dart';

void main() {
  test('demonstração lista três espaços e mantém lançamentos separados',
      () async {
    final response = await demoClient
        .post(Uri.parse('$previewMockUrl/rest/v1/rpc/get_my_houses'));
    final spaces = jsonDecode(response.body) as List;
    expect(spaces.map((space) => space['house_id']),
        demoHouses.map((space) => space.id));

    for (final space in demoHouses) {
      final response = await demoClient.get(
          Uri.parse('$previewMockUrl/rest/v1/entries')
              .replace(queryParameters: {'house_id': 'eq.${space.id}'}));
      final entries = jsonDecode(response.body) as List;
      expect(entries, isNotEmpty);
      expect(entries.every((entry) => entry['house_id'] == space.id), isTrue);
    }
  });

  test('demonstração bloqueia gravação e não expõe lançamentos sem espaço',
      () async {
    final entries = Uri.parse('$previewMockUrl/rest/v1/entries');
    expect(jsonDecode((await demoClient.get(entries)).body), isEmpty);
    expect((await demoClient.post(entries)).statusCode, 403);
  });
}
