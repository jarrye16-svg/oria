import 'package:crypto/crypto.dart';

/// Stable UUID for one recurring entry in its target month.
///
/// It is an idempotency key, not a secret. Repeating the same monthly
/// generation on two devices produces the same row ID.
String recurrenceEntryId({
  required String houseId,
  required String sourceEntryId,
  required String targetMonth,
}) {
  final source = '$houseId|$sourceEntryId|$targetMonth';
  final bytes = sha256.convert(source.codeUnits).bytes.take(16).toList();
  bytes[6] = (bytes[6] & 0x0f) | 0x50;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final hex =
      bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
}
