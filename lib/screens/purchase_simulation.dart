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

  final _cashPrice = TextEditingController();

  @override
  void dispose() {
    _cashPrice.dispose();
    super.dispose();
  }

  int? _priceInCents(String text) {
    final value = tryParseMoney(text);
    if (value == null || value <= 0 || value > 9999999999.99) return null;
    return (value * 100).round();
  }

  @override
  Widget build(BuildContext context) {
    final cents = _priceInCents(_input) ?? 0;
    final valid = cents >= _count;
    final parts = valid ? purchaseInstallments(cents, _count) : const <int>[];
    final cash = _priceInCents(_cashPrice.text);
    final balance = (widget.plannedBalance * 100).round();
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Simular compra')),
      body: SafeArea(
          child: Center(
              child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
            children: [
              Text(monthLabel(widget.month),
                  style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                  'Previsão do mês antes da compra: ${money(widget.plannedBalance)}. Inclui entradas e despesas cadastradas.'),
              const SizedBox(height: 16),
              TextField(
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (value) => setState(() => _input = value),
                  decoration: InputDecoration(
                      labelText:
                          _count == 1 ? 'Preço total' : 'Preço total parcelado',
                      prefixText: 'R\$ ',
                      errorText: _input.isEmpty || valid
                          ? null
                          : 'Confira o preço e o número de parcelas.')),
              if (_input.isEmpty) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Teste uma decisão',
                            style: theme.textTheme.titleMedium),
                        const SizedBox(height: 6),
                        const Text(
                            'Digite um preço para ver quanto a compra reduz a previsão do mês. Em compras parceladas, confira o impacto das próximas parcelas antes de decidir.'),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              DropdownButtonFormField<int>(
                  initialValue: _count,
                  decoration:
                      const InputDecoration(labelText: 'Forma de pagamento'),
                  items: List.generate(
                      12,
                      (i) => DropdownMenuItem(
                          value: i + 1,
                          child: Text(i == 0
                              ? 'À vista'
                              : '${i + 1} parcelas sem juros'))),
                  onChanged: (value) {
                    if (value != null) setState(() => _count = value);
                  }),
              if (!valid && _input.isEmpty) ...[
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.info_outline_rounded),
                  title: const Text('Como a compra afeta o mês'),
                  subtitle: Text(
                      'Uma compra de R\$ 100,00 deixaria a previsão em ${money((balance - 10000) / 100)} neste mês.'),
                ),
              ],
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
                                  Text(money((balance - parts.first) / 100),
                                      style: theme.textTheme.headlineMedium),
                                  Text(
                                      'Impacto em ${monthLabel(widget.month)}: ${money(parts.first / 100)}.'),
                                ])))),
                if (_count > 1) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 4, 18, 8),
                    child: Text(
                        'Após este mês, restam ${money((cents - parts.first) / 100)} em ${_count - 1} ${_count == 2 ? 'parcela' : 'parcelas'}.'),
                  ),
                  ExpansionTile(
                      title: const Text('Ver parcelas por mês'),
                      children: [
                        for (var i = 0; i < parts.length; i++)
                          ListTile(
                              title: Text(monthLabel(DateTime(
                                  widget.month.year, widget.month.month + i))),
                              trailing: Text(money(parts[i] / 100)))
                      ]),
                  const Divider(),
                  const SizedBox(height: 12),
                  Text('Comparar com uma oferta à vista',
                      style: theme.textTheme.titleMedium),
                  const SizedBox(height: 12),
                  TextField(
                    key: const ValueKey('cash-offer'),
                    controller: _cashPrice,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                        labelText: 'Preço à vista (opcional)',
                        prefixText: 'R\$ ',
                        errorText: _cashPrice.text.isNotEmpty && cash == null
                            ? 'Informe um preço válido.'
                            : null),
                    onChanged: (_) => setState(() {}),
                  ),
                  if (cash != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                          liveRegion: true,
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(cash == cents
                                    ? 'Mesmo preço nas duas opções.'
                                    : cash < cents
                                        ? 'À vista custa ${money((cents - cash) / 100)} a menos no total.'
                                        : 'Parcelar custa ${money((cash - cents) / 100)} a menos no total.'),
                                const SizedBox(height: 6),
                                Text(
                                    'Previsão do mês à vista: ${money((balance - cash) / 100)}.'),
                                Text(
                                    'Previsão do mês parcelando: ${money((balance - parts.first) / 100)}.'),
                              ])),
                    ),
                ],
              ],
              const SizedBox(height: 16),
              const Text(
                  'Cenário hipotético. A primeira parcela entra no mês selecionado. Os lançamentos da família são preservados.'),
            ]),
      ))),
    );
  }
}
