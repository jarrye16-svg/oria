import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../models/house_access.dart';
import '../widgets/legal_links.dart';
import '../widgets/page_intro.dart';

class PlansScreen extends StatelessWidget {
  final HouseAccess access;

  const PlansScreen({super.key, required this.access});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Planos do Ovinci')),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const PageIntro(
                eyebrow: 'OVINCI PREMIUM',
                title: 'Continue cuidando da sua casa',
                subtitle:
                    'Seus dados e relatórios continuam disponíveis. Escolha um plano para voltar a criar e editar.',
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: OriaTheme.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: OriaTheme.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Ovinci para sua família',
                        style: TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    const Text('R\$ 19,99 por mês'),
                    const SizedBox(height: 6),
                    Text(
                      'Ainda não há cobrança. Quando a assinatura abrir, ela será renovada todo mês pelo preço mostrado aqui, até você cancelar.',
                      style: TextStyle(color: OriaTheme.muted),
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const _ComingSoonScreen(),
                        ),
                      ),
                      icon: const Icon(Icons.lock_open_rounded),
                      label: const Text('Assinar'),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'O pagamento estará disponível em breve. A assinatura será vinculada à casa e poderá ser feita pela Web ou pela Play Store.',
                      style: TextStyle(color: OriaTheme.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const _PlanPromise(
                icon: Icons.event_busy_outlined,
                title: 'Cancelamento fácil',
                text:
                    'Você poderá cancelar nesta tela, sem multa. O acesso continua até o fim do período pago.',
              ),
              const _PlanPromise(
                icon: Icons.currency_exchange_rounded,
                title: 'Reembolso em até 7 dias',
                text:
                    'Se desistir em até 7 dias da contratação, devolvemos o valor integral.',
              ),
              const SizedBox(height: 6),
              if (access.trialEnd != null)
                Text('Teste encerrado em ${_formatDate(access.trialEnd!)}.'),
              const SizedBox(height: 10),
              Text(
                'Nada será apagado. Você continua podendo consultar e exportar os dados da casa.',
                style: TextStyle(color: OriaTheme.muted),
              ),
              const SizedBox(height: 18),
              const LegalFooter(),
            ],
          ),
        ),
      );

  static String _formatDate(DateTime date) =>
      '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
}

class _PlanPromise extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;

  const _PlanPromise({
    required this.icon,
    required this.title,
    required this.text,
  });

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: OriaTheme.blue),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text(text, style: TextStyle(color: OriaTheme.muted)),
                ],
              ),
            ),
          ],
        ),
      );
}

class _ComingSoonScreen extends StatelessWidget {
  const _ComingSoonScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Assinatura')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.hourglass_top_rounded, size: 42),
                SizedBox(height: 14),
                Text('Em breve',
                    style:
                        TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                SizedBox(height: 8),
                Text(
                  'A assinatura do Ovinci estará disponível em breve. Seus dados continuam acessíveis e seguros.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
}
