import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../services/push_notification_service.dart';

class PushDeviceSettings extends StatefulWidget {
  const PushDeviceSettings({
    super.key,
    required this.houseId,
    required this.refreshToken,
    this.service,
  });

  final String houseId;
  final int refreshToken;
  final PushNotificationService? service;

  @override
  State<PushDeviceSettings> createState() => _PushDeviceSettingsState();
}

class _PushDeviceSettingsState extends State<PushDeviceSettings>
    with WidgetsBindingObserver {
  late final _push = widget.service ?? PushNotificationService();
  PushDeviceStatus? _status;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void didUpdateWidget(PushDeviceSettings oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshToken != oldWidget.refreshToken ||
        widget.houseId != oldWidget.houseId) _refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_busy) return;
    setState(() => _busy = true);
    final status = await _push.readState();
    if (!mounted) return;
    setState(() {
      _status = status;
      _busy = false;
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggle(bool enabled) async {
    if (_busy) return;
    setState(() => _busy = true);
    PushDeviceStatus status;
    try {
      if (enabled) {
        await _push.enableForThisDevice();
      } else {
        await _push.disableForThisDevice();
      }
      status = await _push.readState();
    } on PushPermissionDeniedException {
      status = await _push.readState();
    } catch (_) {
      status = PushDeviceStatus.error;
      _showMessage(enabled
          ? 'Não consegui confirmar o registro deste aparelho.'
          : 'Não consegui confirmar a desativação no servidor. Abra Ajustes novamente para sincronizar.');
    }
    if (!mounted) return;
    setState(() {
      _status = status;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final enabled = _status == PushDeviceStatus.active;
    final canToggle = !_busy &&
        switch (_status) {
          PushDeviceStatus.inactive ||
          PushDeviceStatus.active ||
          PushDeviceStatus.error =>
            true,
          _ => false,
        };
    final label = switch (_status) {
      null => 'Verificando este aparelho…',
      PushDeviceStatus.active => 'Ativadas',
      PushDeviceStatus.inactive => 'Desativadas',
      PushDeviceStatus.blocked =>
        'Permissão bloqueada. Libere as notificações do Ovinci nas configurações do navegador ou do aparelho.',
      PushDeviceStatus.installRequired =>
        'Adicione o Ovinci à Tela de Início e abra pelo ícone para ativar as notificações.',
      PushDeviceStatus.unsupported =>
        'Notificações indisponíveis neste navegador ou aplicativo.',
      PushDeviceStatus.error =>
        'Erro ao confirmar o registro. Tente ativar novamente ou reabra Ajustes.',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          secondary: Icon(
              enabled
                  ? Icons.notifications_outlined
                  : Icons.notifications_off_outlined,
              color: OriaTheme.blue),
          title: const Text('Notificações neste aparelho'),
          subtitle: Text(label,
              style: enabled ? TextStyle(color: OriaTheme.success) : null),
          value: enabled,
          onChanged: canToggle ? _toggle : null,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
          child: Text(
            'As preferências são individuais para cada aparelho.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}
