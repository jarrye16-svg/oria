enum HouseAccessStatus {
  inTrial('em_teste'),
  active('ativa'),
  trialExpired('teste_expirado'),
  subscriptionExpired('assinatura_vencida'),
  canceled('cancelada');

  const HouseAccessStatus(this.value);
  final String value;

  static HouseAccessStatus parse(Object? value) =>
      HouseAccessStatus.values.firstWhere((status) => status.value == value,
          orElse: () => HouseAccessStatus.trialExpired);
}

class HouseAccess {
  final String houseId;
  final HouseAccessStatus status;
  final DateTime? trialStart;
  final DateTime? trialEnd;
  final DateTime? accessUntil;
  final String? subscriptionOrigin;
  final DateTime serverNow;
  final int? trialDaysRemaining;
  final bool canRead;
  final bool canWrite;

  const HouseAccess({
    required this.houseId,
    required this.status,
    required this.serverNow,
    required this.canRead,
    required this.canWrite,
    this.trialStart,
    this.trialEnd,
    this.accessUntil,
    this.subscriptionOrigin,
    this.trialDaysRemaining,
  });

  factory HouseAccess.fromMap(Map<String, dynamic> map) => HouseAccess(
        houseId: map['house_id'] as String,
        status: HouseAccessStatus.parse(map['access_status']),
        trialStart: _date(map['trial_start']),
        trialEnd: _date(map['trial_end']),
        accessUntil: _dateTime(map['access_until']),
        subscriptionOrigin: map['subscription_origin'] as String?,
        serverNow: DateTime.parse(map['server_now'] as String).toUtc(),
        trialDaysRemaining: (map['trial_days_remaining'] as num?)?.toInt(),
        canRead: map['can_read'] == true,
        canWrite: map['can_write'] == true,
      );

  Map<String, dynamic> toCacheMap() => {
        'house_id': houseId,
        'access_status': status.value,
        'trial_start': trialStart?.toIso8601String(),
        'trial_end': trialEnd?.toIso8601String(),
        'access_until': accessUntil?.toUtc().toIso8601String(),
        'subscription_origin': subscriptionOrigin,
        'server_now': serverNow.toUtc().toIso8601String(),
        'trial_days_remaining': trialDaysRemaining,
        'can_read': canRead,
        'can_write': canWrite,
      };

  static DateTime? _date(Object? value) =>
      value == null ? null : DateTime.parse(value as String);

  static DateTime? _dateTime(Object? value) =>
      value == null ? null : DateTime.parse(value as String).toUtc();
}
