import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:oria/models/house_access.dart';
import 'package:oria/services/house_access_service.dart';

Map<String, dynamic> _serverState({
  String status = 'em_teste',
  int? days = 30,
  bool canWrite = true,
  String? trialEnd = '2027-01-09',
}) =>
    {
      'house_id': 'house-1',
      'access_status': status,
      'trial_start': '2026-12-11',
      'trial_end': trialEnd,
      'access_until': null,
      'subscription_origin': null,
      'server_now': '2026-12-11T12:00:00Z',
      'trial_days_remaining': days,
      'can_read': true,
      'can_write': canWrite,
    };

void main() {
  test('conta nova usa o estado enviado pelo servidor', () {
    final access = HouseAccess.fromMap(_serverState());
    expect(access.status, HouseAccessStatus.inTrial);
    expect(access.trialDaysRemaining, 30);
    expect(access.canWrite, isTrue);
  });

  test('último dia e dia seguinte são decisões do servidor', () {
    final lastDay = HouseAccess.fromMap(
      _serverState(days: 1, trialEnd: '2027-01-09'),
    );
    final nextDay = HouseAccess.fromMap(
      _serverState(
        status: 'teste_expirado',
        days: 0,
        canWrite: false,
        trialEnd: '2027-01-09',
      ),
    );
    expect(lastDay.canWrite, isTrue);
    expect(nextDay.canRead, isTrue);
    expect(nextDay.canWrite, isFalse);
  });

  test('relógio local adiantado ou atrasado não recalcula o prazo', () {
    final response = _serverState(days: 12);
    response['server_now'] = '2026-12-29T12:00:00Z';
    final access = HouseAccess.fromMap(response);
    expect(access.trialDaysRemaining, 12);
    expect(access.status, HouseAccessStatus.inTrial);
  });

  test('cache offline é aceito até 3 dias e rejeitado depois', () {
    final now = DateTime.utc(2026, 12, 11, 12);
    final cache = jsonEncode({
      'received_at': now.toIso8601String(),
      'access': _serverState(days: 10),
    });

    expect(
      HouseAccessService.parseFreshCache(
        cache,
        nowUtc: now.add(const Duration(days: 3)),
      ),
      isNotNull,
    );
    expect(
      HouseAccessService.parseFreshCache(
        cache,
        nowUtc: now.add(const Duration(days: 3, seconds: 1)),
      ),
      isNull,
    );
    expect(
      HouseAccessService.parseFreshCache(
        cache,
        nowUtc: now.subtract(const Duration(minutes: 1)),
      ),
      isNull,
    );
  });
}
