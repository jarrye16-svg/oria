import 'package:flutter_test/flutter_test.dart';
import 'package:oria/core/recurrence_id.dart';

void main() {
  test('same source and month always use the same UUID', () {
    final first = recurrenceEntryId(
      houseId: 'house-1',
      sourceEntryId: 'entry-1',
      targetMonth: '2027-01-01',
    );
    final second = recurrenceEntryId(
      houseId: 'house-1',
      sourceEntryId: 'entry-1',
      targetMonth: '2027-01-01',
    );

    expect(first, second);
    expect(first,
        matches(RegExp(r'^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$')));
  });

  test('different source or target month uses a different UUID', () {
    final base = recurrenceEntryId(
      houseId: 'house-1',
      sourceEntryId: 'entry-1',
      targetMonth: '2027-01-01',
    );

    expect(
      recurrenceEntryId(
        houseId: 'house-1',
        sourceEntryId: 'entry-2',
        targetMonth: '2027-01-01',
      ),
      isNot(base),
    );
    expect(
      recurrenceEntryId(
        houseId: 'house-1',
        sourceEntryId: 'entry-1',
        targetMonth: '2027-02-01',
      ),
      isNot(base),
    );
  });
}
