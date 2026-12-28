import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/theme.dart';
import '../core/legal.dart';

Future<void> openLegalUri(BuildContext context, Uri uri) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    opened = false;
  }
  if (!opened) {
    messenger?.showSnackBar(SnackBar(
      content: Text('Não consegui abrir. Acesse: ${uri.toString()}'),
    ));
  }
}

/// Rodapé com os documentos, o responsável pelo app e o contato.
class LegalFooter extends StatelessWidget {
  const LegalFooter({super.key});

  @override
  Widget build(BuildContext context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            children: [
              _LegalLink(label: 'Privacidade', uri: privacyPolicyUri),
              _LegalLink(label: 'Termos e cookies', uri: termsUri),
              _LegalLink(label: 'Contato', uri: legalContactUri),
            ],
          ),
          Text(
            'Um produto Parlavinci · $legalContactEmail',
            textAlign: TextAlign.center,
            style: TextStyle(color: OriaTheme.muted, fontSize: 12),
          ),
        ],
      );
}

class _LegalLink extends StatelessWidget {
  final String label;
  final Uri uri;

  const _LegalLink({required this.label, required this.uri});

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: () => openLegalUri(context, uri),
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
        ),
        child: Text(label),
      );
}

/// Aceite obrigatório no cadastro. Nunca vem marcado.
class LegalConsentField extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const LegalConsentField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  static const requiredMessage =
      'Para criar a conta, aceite os Termos e a Política de Privacidade.';

  @override
  Widget build(BuildContext context) => FormField<bool>(
        initialValue: value,
        validator: (_) => value ? null : requiredMessage,
        builder: (field) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Material(
              type: MaterialType.transparency,
              child: CheckboxListTile(
                value: value,
                onChanged: (next) {
                  onChanged(next ?? false);
                  field.didChange(next ?? false);
                },
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text(
                  'Li e aceito os Termos de Uso e a Política de Privacidade.',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ),
            Wrap(
              children: [
                _LegalLink(label: 'Ler os Termos', uri: termsUri),
                _LegalLink(label: 'Ler a Política', uri: privacyPolicyUri),
              ],
            ),
            if (field.hasError && !value)
              Padding(
                padding: const EdgeInsets.only(left: 10, top: 4),
                child: Text(
                  field.errorText!,
                  style: TextStyle(color: OriaTheme.danger, fontSize: 12),
                ),
              ),
          ],
        ),
      );
}
