import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oria/core/formatters.dart';

void main() {
  test('display and form use Brazilian decimal and thousands separators', () {
    for (final fixture
        in {1146.0: '1.146,00', 120.0: '120,00', 80.5: '80,50'}.entries) {
      expect(
          money(fixture.key).replaceAll('\u00a0', ' '), 'R\$ ${fixture.value}');
      expect(formatMoneyInputValue(fixture.key), fixture.value);
      expect(tryParseMoney(fixture.value), fixture.key);
    }
  });
  test('typing whole numbers does not multiply previously added cents', () {
    const formatter = MoneyInputFormatter();
    var value = TextEditingValue.empty;
    for (final char in '2500'.split('')) {
      value = formatter.formatEditUpdate(
        value,
        TextEditingValue(text: value.text + char),
      );
    }
    expect(value.text, '2500');
    expect(parseMoney(value.text), 2500);
  });
  test('decimals, deletions and invalid characters preserve editing', () {
    const formatter = MoneyInputFormatter();
    const old = TextEditingValue(text: '10,5');
    expect(
      formatter
          .formatEditUpdate(old, const TextEditingValue(text: '10,50'))
          .text,
      '10,50',
    );
    expect(
      formatter.formatEditUpdate(old, const TextEditingValue(text: '10,')).text,
      '10,',
    );
    expect(
      formatter.formatEditUpdate(old, const TextEditingValue(text: '10x5')),
      old,
    );
  });
}
