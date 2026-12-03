import 'package:flutter/material.dart';

import '../core/formatters.dart';

/// The first installments absorb the residual cents. Their sum is the total.
List<int> purchaseInstallments(int totalCents, int count) {
  if (count < 1 || count > 12 || totalCents < count) {
    throw ArgumentError('Cada parcela precisa ter pelo menos um centavo.');
  }
  return List.generate(count,
      (index) => totalCents ~/ count + (index < totalCents % count ? 1 : 0));
}

class PurchaseSimulation extends StatefulWidget {
  const PurchaseSimulation(
      {super.key, required this.month, required this.plannedBalance});
  final DateTime month;
  final double plannedBalance;

  @override
  State<PurchaseSimulation> createState() => _PurchaseSimulationState();
}

class _PurchaseSimulationState extends State<PurchaseSimulation> {
  String _input = '';
  int _count = 1;

  @override
  Widget build(BuildContext context) {
    final amount = tryParseMoney(_input);
    final cents = amount == null || amount <= 0 || amount > 9999999999.99
        ? 0
        : (amount * 100).round();
    final valid = cents >= _count;
    final parts = valid ? purchaseInstallments(cents, _count) : const <int>[];
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Simular compra')),
      body: SafeArea(
          child: Center(
              child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Text(monthLabel(widget.month), style: theme.textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(
              'Previsão do mês antes da compra: ${money(widget.plannedBalance)}. Inclui entradas e despesas cadastradas.'),
          const SizedBox(height: 24),
          TextField(
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              onChanged: (value) => setState(() => _input = value),
              decoration: InputDecoration(
                  labelText: 'Preço total',
                  prefixText: 'R\$ ',
                  errorText: _input.isEmpty || valid
                      ? null
                      : 'Confira o preço e o número de parcelas.')),
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
              initialValue: _count,
              decoration:
                  const InputDecoration(labelText: 'Forma de pagamento'),
              items: List.generate(
                  12,
                  (i) => DropdownMenuItem(
                      value: i + 1,
                      child: Text(
                          i == 0 ? 'À vista' : '${i + 1} parcelas sem juros'))),
              onChanged: (value) {
                if (value != null) setState(() => _count = value);
              }),
          if (valid) ...[
            const SizedBox(height: 24),
            Semantics(
                liveRegion: true,
                child: Card(
                    child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Previsão do mês com a compra'),
                              Text(
                                  money(((widget.plannedBalance * 100).round() -
                                          parts.first) /
                                      100),
                                  style: theme.textTheme.headlineMedium),
                              Text(
                                  'Impacto em ${monthLabel(widget.month)}: ${money(parts.first / 100)}.'),
                            ])))),
            if (_count > 1)
              ExpansionTile(
                  title: const Text('Ver parcelas por mês'),
                  children: [
                    for (var i = 0; i < parts.length; i++)
                      ListTile(
                          title: Text(monthLabel(DateTime(
                              widget.month.year, widget.month.month + i))),
                          trailing: Text(money(parts[i] / 100)))
                  ]),
          ],
          const SizedBox(height: 16),
          const Text(
              'Cenário hipotético. A primeira parcela entra no mês selecionado. Os lançamentos da família são preservados.'),
        ]),
      ))),
    );
  }
}
