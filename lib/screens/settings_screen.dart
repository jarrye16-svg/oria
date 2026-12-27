import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../core/legal.dart';
import '../widgets/legal_links.dart';
import '../widgets/account_deletion_button.dart';
import '../models/entry.dart';
import '../models/entry_group.dart';
import '../models/house.dart';
import '../models/house_access.dart';
import '../services/auth_service.dart';
import '../services/house_service.dart';
import '../services/member_service.dart';
import '../widgets/push_device_settings.dart';
import '../widgets/oria_icon.dart';
import '../widgets/parlavinci_signature.dart';
import '../widgets/theme_mode_selector.dart';
import 'category_settings_screen.dart';
import 'entry_backup_screen.dart';
import 'members_screen.dart';
import 'public_share_screen.dart';
import 'plans_screen.dart';

class SettingsScreen extends StatefulWidget {
  final House house;
  final DateTime month;
  final List<EntryGroup> groups;
  final List<Entry> entries;
  final Future<void> Function() onRefresh;
  final VoidCallback? onSwitchHouse;
  final Future<void> Function()? onFamilyChanged;
  final HouseAccess? access;
  final VoidCallback? onOpenPlans;
  final int refreshToken;

  const SettingsScreen({
    super.key,
    required this.house,
    required this.month,
    required this.groups,
    required this.entries,
    required this.onRefresh,
    this.onSwitchHouse,
    this.onFamilyChanged,
    this.access,
    this.onOpenPlans,
    this.refreshToken = 0,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _familyBusy = false;
  final _houses = HouseService();

  Future<void> _manageFamily() async {
    if (_familyBusy) return;
    final house = widget.house;
    final refresh = widget.onFamilyChanged;
    if (refresh == null) return;
    setState(() => _familyBusy = true);
    try {
      final owner = await _houses.ownsHouse(house.id);
      if (!mounted) return;
      final confirmation = await showDialog<({bool transfer, String name})>(
        context: context,
        builder: (context) {
          var typed = '';
          return StatefulBuilder(
            builder: (context, update) => AlertDialog(
              scrollable: true,
              title: Text(owner ? 'Gerenciar família' : 'Sair da família?'),
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(owner
                      ? 'Excluir “${house.name}” apaga permanentemente os lançamentos, cartões, metas e convites da família para todos os membros. Sua conta continua ativa.'
                      : 'Você perderá acesso a “${house.name}”. Os lançamentos e o acesso dos outros membros serão preservados.'),
                  if (owner) ...[
                    const SizedBox(height: 12),
                    TextField(
                      onChanged: (value) => update(() => typed = value),
                      decoration: InputDecoration(
                        labelText: 'Digite o nome exato',
                        hintText: house.name,
                      ),
                    ),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancelar'),
                ),
                if (owner)
                  TextButton(
                    onPressed: () =>
                        Navigator.of(context).pop((transfer: true, name: '')),
                    child: const Text('Transferir e sair'),
                  ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.error,
                    foregroundColor: Theme.of(context).colorScheme.onError,
                  ),
                  onPressed: owner && typed.trim() != house.name.trim()
                      ? null
                      : () => Navigator.of(context)
                          .pop((transfer: false, name: typed.trim())),
                  child: Text(owner ? 'Excluir família' : 'Sair da família'),
                ),
              ],
            ),
          );
        },
      );
      if (confirmation == null || !mounted) return;
      if (confirmation.transfer) {
        if (!await _transferAndLeave(house)) return;
      } else if (owner) {
        await _houses.deleteFamily(house.id, confirmation.name);
      } else {
        await _houses.leaveFamily(house.id);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(owner && !confirmation.transfer
            ? 'Família excluída.'
            : 'Você saiu da família.'),
      ));
      await refresh();
    } catch (error) {
      if (!mounted) return;
      final detail = error.toString();
      final message = detail.contains('ORIA_FAMILY_LAST_ADMIN')
          ? 'Antes de sair, torne outro membro administrador.'
          : detail.contains('ORIA_FAMILY_CONFIRMATION')
              ? 'O nome da família mudou. Confira e tente novamente.'
              : 'Não consegui confirmar a operação. Atualize suas famílias antes de tentar novamente.';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _familyBusy = false);
    }
  }

  Future<bool> _transferAndLeave(House house) async {
    final actorId = AuthService().currentUser?.id;
    final members = (await MemberService().getMembers(house.id))
        .where((m) => m.status == 'active' && m.userId != actorId)
        .toList();
    if (!mounted) return false;
    if (members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text(
            'Convide outro membro para poder transferir a família e sair.'),
      ));
      return false;
    }
    String? selected;
    var name = '';
    final confirmation = await showDialog<({String successor, String name})>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          scrollable: true,
          title: const Text('Transferir família e sair'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                  'A pessoa escolhida se torna proprietária e pode gerenciar a família. Você perde o acesso. Os lançamentos e os demais membros são preservados.'),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: selected,
                isExpanded: true,
                decoration:
                    const InputDecoration(labelText: 'Novo proprietário'),
                items: [
                  for (final member in members)
                    DropdownMenuItem(
                      value: member.userId,
                      child: Text(member.fullName ?? member.email,
                          overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (value) => update(() => selected = value),
              ),
              TextField(
                onChanged: (value) => update(() => name = value),
                decoration: InputDecoration(
                    labelText: 'Digite o nome exato', hintText: house.name),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancelar')),
            FilledButton(
              onPressed: selected == null || name.trim() != house.name.trim()
                  ? null
                  : () => Navigator.of(context)
                      .pop((successor: selected!, name: name.trim())),
              child: const Text('Transferir e sair'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || confirmation == null) return false;
    await _houses.transferFamilyAndLeave(
        house.id, confirmation.successor, confirmation.name);
    return true;
  }

  Future<void> _editProfile() async {
    final auth = AuthService();
    final user = auth.currentUser;
    if (user == null) return;
    final name = TextEditingController(
      text:
          '${user.userMetadata?['full_name'] ?? user.email?.split('@').first ?? ''}',
    );
    final password = TextEditingController();
    final currentPassword = TextEditingController();
    final confirmation = TextEditingController();
    var saving = false;
    String? error;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Editar perfil e senha'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Nome'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: currentPassword,
                  obscureText: true,
                  autofillHints: const [AutofillHints.password],
                  decoration: const InputDecoration(
                    labelText: 'Senha atual',
                    helperText: 'Necessária se for trocar a senha.',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: password,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Nova senha (opcional)',
                    helperText: 'Use pelo menos 8 caracteres.',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: confirmation,
                  obscureText: true,
                  decoration:
                      const InputDecoration(labelText: 'Confirmar nova senha'),
                ),
                if (error != null) ...[
                  const SizedBox(height: 12),
                  Align(
                      alignment: Alignment.centerLeft,
                      child: Text(error!,
                          style: TextStyle(color: OriaTheme.danger))),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed:
                  saving ? null : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (name.text.trim().length < 2) {
                        setDialogState(() =>
                            error = 'Informe um nome com pelo menos 2 letras.');
                        return;
                      }
                      if (password.text.isNotEmpty &&
                          password.text.length < 8) {
                        setDialogState(() => error =
                            'A nova senha precisa ter pelo menos 8 caracteres.');
                        return;
                      }
                      if (password.text != confirmation.text) {
                        setDialogState(() => error = 'As senhas não conferem.');
                        return;
                      }
                      if (password.text.isNotEmpty &&
                          currentPassword.text.isEmpty) {
                        setDialogState(() => error = 'Informe a senha atual.');
                        return;
                      }
                      setDialogState(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        await auth.updateProfile(
                          name: name.text,
                          password:
                              password.text.isEmpty ? null : password.text,
                          currentPassword: currentPassword.text,
                        );
                        if (dialogContext.mounted)
                          Navigator.of(dialogContext).pop();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Perfil atualizado.')),
                          );
                        }
                      } catch (_) {
                        if (!dialogContext.mounted) return;
                        setDialogState(() {
                          saving = false;
                          error = password.text.isNotEmpty
                              ? 'Não consegui trocar a senha. Confira a senha atual e tente novamente.'
                              : 'Não consegui atualizar o perfil. Confira a conexão e tente novamente.';
                        });
                      }
                    },
              child: saving ? const Text('Salvando...') : const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    password.dispose();
    currentPassword.dispose();
    confirmation.dispose();
  }

  Future<void> _openCategories() async {
    if (widget.access != null && !widget.access!.canWrite) {
      widget.onOpenPlans?.call();
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => CategorySettingsScreen(
          house: widget.house,
          groups: widget.groups,
          onChanged: widget.onRefresh,
        ),
      ),
    );

    await widget.onRefresh();
  }

  void _openPublicShare() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const PublicShareScreen()));
  }

  void _openMembers() {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => MembersScreen(house: widget.house)),
    );
  }

  Future<void> _signOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.logout_rounded, color: OriaTheme.blue),
        title: const Text('Sair do Ovinci?'),
        content: const Text(
          'Você poderá entrar novamente com seu e-mail e senha. Os dados da casa continuarão salvos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Continuar no Ovinci'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sair da conta'),
          ),
        ],
      ),
    );

    if (confirmed == true) await AuthService().signOut();
  }

  @override
  Widget build(BuildContext context) {
    final email = AuthService().currentUser?.email ?? 'Conta conectada';

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 110),
        children: [
          _HouseSummaryCard(
              house: widget.house, email: email, onTap: _editProfile),
          if (widget.access?.status == HouseAccessStatus.inTrial &&
              widget.access?.trialEnd != null) ...[
            const SizedBox(height: 12),
            _TrialSettingsCard(access: widget.access!),
          ],
          if (widget.access != null && !widget.access!.canWrite) ...[
            const SizedBox(height: 12),
            _ReadOnlySettingsCard(
              onOpenPlans: widget.onOpenPlans ??
                  () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => PlansScreen(access: widget.access!),
                      )),
            ),
          ],
          const SizedBox(height: 24),
          const _SettingsSection(
            title: 'Aparência',
            subtitle: 'Escolha como o Ovinci aparece neste aparelho.',
            children: [
              Padding(
                padding: EdgeInsets.all(14),
                child: ThemeModeSelector(),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _SettingsSection(
            title: 'Notificações',
            subtitle: 'Fique por dentro das movimentações da sua casa.',
            children: [
              PushDeviceSettings(
                  houseId: widget.house.id, refreshToken: widget.refreshToken),
            ],
          ),
          const SizedBox(height: 18),
          _SettingsSection(
            title: 'Casa e pessoas',
            subtitle: 'Alterne entre casas e gerencie o acesso compartilhado.',
            children: [
              if (widget.onSwitchHouse != null)
                _SettingsTile(
                  icon: Icons.swap_horiz_rounded,
                  title: 'Minhas casas e famílias',
                  subtitle:
                      'Troque de casa ou entre em outra família com esta conta.',
                  onTap: widget.onSwitchHouse,
                ),
              _SettingsTile(
                icon: Icons.group_add_rounded,
                title: 'Membros e convites',
                subtitle: widget.house.isAdmin
                    ? 'Convide pessoas e gerencie quem acessa esta casa.'
                    : 'Somente administradores podem gerenciar convites.',
                onTap: widget.house.isAdmin ? _openMembers : null,
                locked: !widget.house.isAdmin,
              ),
              _SettingsTile(
                icon: Icons.sell_rounded,
                title: 'Categorias',
                subtitle: widget.house.isAdmin
                    ? 'Crie, edite ou remova categorias de entradas e contas.'
                    : 'Somente administradores podem editar categorias.',
                onTap: widget.house.isAdmin ? _openCategories : null,
                locked: !widget.house.isAdmin,
              ),
              if (widget.onFamilyChanged != null)
                _SettingsTile(
                  icon: Icons.logout_rounded,
                  title: 'Sair ou excluir família',
                  subtitle: 'Gerencie seu vínculo com esta família.',
                  loading: _familyBusy,
                  onTap: _familyBusy ? null : _manageFamily,
                ),
            ],
          ),
          const SizedBox(height: 18),
          _SettingsSection(
            title: 'Seus dados',
            subtitle: 'Faça uma cópia ou restaure lançamentos desta casa.',
            children: [
              _SettingsTile(
                icon: Icons.save_alt_rounded,
                title: 'Exportar ou restaurar',
                subtitle:
                    'Baixe uma cópia em CSV ou restaure um arquivo salvo.',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => EntryBackupScreen(
                      house: widget.house,
                      onChanged: widget.onRefresh,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _SettingsSection(
            title: 'Indique o Ovinci',
            subtitle:
                'Compartilhe o app sem compartilhar os dados da sua casa.',
            children: [
              _SettingsTile(
                icon: Icons.ios_share_rounded,
                title: 'Compartilhar o Ovinci',
                subtitle:
                    'A pessoa cria sua conta e pode entrar em outra família.',
                onTap: _openPublicShare,
              ),
            ],
          ),
          const SizedBox(height: 18),
          _SettingsSection(
            title: 'Privacidade e termos',
            subtitle: 'Saiba quais dados usamos e quais são seus direitos.',
            children: [
              _SettingsTile(
                icon: Icons.privacy_tip_outlined,
                title: 'Política de Privacidade',
                subtitle: 'Dados coletados, finalidades e seus direitos.',
                onTap: () => openLegalUri(context, privacyPolicyUri),
              ),
              _SettingsTile(
                icon: Icons.description_outlined,
                title: 'Termos de Uso e cookies',
                subtitle: 'Regras do serviço, preço, cancelamento e reembolso.',
                onTap: () => openLegalUri(context, termsUri),
              ),
              _SettingsTile(
                icon: Icons.mail_outline_rounded,
                title: 'Falar com a gente',
                subtitle: legalContactEmail,
                onTap: () => openLegalUri(context, legalContactUri),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _AccountCard(email: email, onSignOut: _signOut, onEdit: _editProfile),
          const AccountDeletionButton(),
          const SizedBox(height: 14),
          Center(
            child: Text(
              'Ovinci · Sua casa, seu mês, seu controle.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: OriaTheme.muted,
                    fontWeight: FontWeight.w600,
                  ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 18),
          Center(
            child: Semantics(
              label: 'Parlavinci',
              image: true,
              child: const ParlavinciLogo(height: 34),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _HouseSummaryCard extends StatelessWidget {
  final House house;
  final String email;
  final VoidCallback onTap;

  const _HouseSummaryCard(
      {required this.house, required this.email, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(26),
        child: Ink(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [OriaTheme.heroStart, OriaTheme.heroEnd],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                  color: OriaTheme.shadow,
                  blurRadius: 20,
                  offset: Offset(0, 8)),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .16),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: const Icon(Icons.home_rounded,
                    color: Colors.white, size: 27),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      house.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 9),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .14),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        house.isAdmin
                            ? 'Administrador da casa'
                            : 'Membro da casa',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.edit_outlined, color: Colors.white70),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrialSettingsCard extends StatelessWidget {
  final HouseAccess access;

  const _TrialSettingsCard({required this.access});

  @override
  Widget build(BuildContext context) {
    final end = access.trialEnd!;
    final date =
        '${end.day.toString().padLeft(2, '0')}/${end.month.toString().padLeft(2, '0')}/${end.year}';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: OriaTheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.auto_awesome_rounded, color: OriaTheme.blue),
          const SizedBox(width: 10),
          Expanded(child: Text('Teste gratuito até $date')),
        ],
      ),
    );
  }
}

class _ReadOnlySettingsCard extends StatelessWidget {
  final VoidCallback onOpenPlans;

  const _ReadOnlySettingsCard({required this.onOpenPlans});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: OriaTheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: OriaTheme.cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('A casa está em modo de consulta'),
            const SizedBox(height: 4),
            const Text('Seus dados e exportações continuam disponíveis.'),
            TextButton.icon(
              onPressed: onOpenPlans,
              icon: const Icon(Icons.workspace_premium_rounded),
              label: const Text('Ver planos'),
            ),
          ],
        ),
      );
}

class _SettingsSection extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<Widget> children;

  const _SettingsSection({
    required this.title,
    required this.subtitle,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  color: OriaTheme.muted,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: OriaTheme.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: OriaTheme.cardBorder),
          ),
          child: Column(
            children: [
              for (var index = 0; index < children.length; index++) ...[
                if (index > 0)
                  Padding(
                    padding: EdgeInsets.only(left: 72),
                    child: Divider(height: 1, color: OriaTheme.cardBorder),
                  ),
                children[index],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData? icon;
  final OriaGlyph? glyph;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool locked;
  final bool loading;

  const _SettingsTile({
    this.icon,
    this.glyph,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.locked = false,
    this.loading = false,
  }) : assert((icon == null) != (glyph == null));

  @override
  Widget build(BuildContext context) {
    final foreground = locked ? OriaTheme.muted : OriaTheme.text;
    final iconColor = locked ? OriaTheme.muted : OriaTheme.blue;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(24),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: locked ? OriaTheme.background : OriaTheme.surfaceAlt,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: glyph == null
                    ? Icon(icon, color: iconColor)
                    : OriaIcon(glyph!, color: iconColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: foreground,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: OriaTheme.muted,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (loading)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(
                  locked
                      ? Icons.lock_outline_rounded
                      : Icons.chevron_right_rounded,
                  color: OriaTheme.muted,
                  size: 20,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  final String email;
  final VoidCallback onSignOut;
  final VoidCallback onEdit;

  const _AccountCard(
      {required this.email, required this.onSignOut, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: OriaTheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: OriaTheme.cardBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: OriaTheme.surfaceAlt,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(Icons.person_outline_rounded, color: OriaTheme.blue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Sua conta',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 3),
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: OriaTheme.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'Editar perfil e senha',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined),
            color: OriaTheme.blue,
          ),
          IconButton(
            tooltip: 'Sair da conta',
            onPressed: onSignOut,
            icon: const Icon(Icons.logout_rounded),
            color: OriaTheme.muted,
          ),
        ],
      ),
    );
  }
}
