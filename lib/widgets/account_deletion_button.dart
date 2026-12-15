import 'package:flutter/material.dart';

import '../services/auth_service.dart';

class AccountDeletionButton extends StatefulWidget {
  final bool enabled;
  const AccountDeletionButton({super.key, this.enabled = true});
  @override
  State<AccountDeletionButton> createState() => _AccountDeletionButtonState();
}

class _AccountDeletionButtonState extends State<AccountDeletionButton> {
  bool _busy = false;

  @override
  Widget build(BuildContext context) => TextButton.icon(
        onPressed: _busy || !widget.enabled ? null : _deleteAccount,
        icon: const Icon(Icons.person_remove_outlined),
        label: Text(_busy ? 'Excluindo conta…' : 'Excluir minha conta'),
        style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error),
      );

  Future<void> _deleteAccount() async {
    if (_busy) return;
    var typed = '';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          title: const Text('Excluir minha conta?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                  'Sua conta e seus acessos serão removidos permanentemente. Os lançamentos compartilhados ficam com as famílias, sem o vínculo com seu perfil. Transfira ou exclua as famílias das quais você é proprietário antes de continuar.'),
              const SizedBox(height: 12),
              TextField(
                onChanged: (value) => update(() => typed = value),
                decoration: const InputDecoration(
                    labelText: 'Digite $accountDeletionPhrase'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancelar')),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError),
              onPressed: typed.trim() == accountDeletionPhrase
                  ? () => Navigator.of(context).pop(true)
                  : null,
              child: const Text('Excluir conta'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _busy = true);
    try {
      await AuthService().deleteOwnAccount(typed.trim());
    } catch (error) {
      if (!mounted) return;
      final detail = error.toString();
      final message = detail.contains('ORIA_ACCOUNT_RECENT_LOGIN')
          ? 'Saia da sua conta e entre novamente para confirmar a exclusão.'
          : detail.contains('ORIA_ACCOUNT_OWNS_FAMILY')
              ? 'Transfira ou exclua suas famílias antes de excluir a conta.'
              : detail.contains('ORIA_FAMILY_LAST_ADMIN')
                  ? 'Deixe outro administrador ativo em cada família antes de excluir a conta.'
                  : 'Não consegui confirmar a exclusão da conta. Entre novamente para conferir.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
