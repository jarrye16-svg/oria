import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../lib/services/push_notification_service.dart';
import '../lib/widgets/push_device_settings.dart';

class FakePush extends PushNotificationService {
  PushDeviceStatus status = PushDeviceStatus.inactive;

  @override
  Future<PushDeviceStatus> readState() async => status;

  @override
  Future<void> enableForThisDevice() async {
    status = PushDeviceStatus.active;
  }

  @override
  Future<void> disableForThisDevice() async {
    status = PushDeviceStatus.inactive;
  }
}

void main() {
  Future<void> show(WidgetTester tester, FakePush service,
      {int revision = 0}) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: PushDeviceSettings(
            houseId: 'house-a',
            refreshToken: revision,
            service: service,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('settings show only the device preference as an action',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final service = FakePush();
    await show(tester, service);
    expect(find.text('Desativadas'), findsOneWidget);
    expect(find.byType(ListTile), findsOneWidget);
    expect(find.text('Enviar notificação de teste'), findsNothing);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('Ativadas'), findsOneWidget);
    expect(find.text('Enviar notificação de teste'), findsNothing);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.text('Desativadas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'refresh reflects blocked permission without an actionable switch',
      (tester) async {
    final service = FakePush()..status = PushDeviceStatus.active;
    await show(tester, service);
    service.status = PushDeviceStatus.blocked;
    await show(tester, service, revision: 1);
    expect(find.textContaining('Permissão bloqueada'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).onChanged, isNull);
    expect(find.text('Enviar notificação de teste'), findsNothing);
  });
}
