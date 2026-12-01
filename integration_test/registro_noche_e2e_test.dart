import 'dart:io';

import 'package:dreampulse/app.dart';
import 'package:dreampulse/services/notification_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive/hive.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late Directory directorio;

  Future<void> abrirCajas() async {
    Hive.init(directorio.path);
    await Future.wait([
      Hive.openBox<Map<dynamic, dynamic>>('registros'),
      Hive.openBox<Map<dynamic, dynamic>>('perfil'),
      Hive.openBox<Map<dynamic, dynamic>>('ajustes'),
      Hive.openBox<bool>('sesion'),
    ]);
  }

  Future<void> iniciarApp(WidgetTester tester) async {
    await tester.pumpWidget(
      DreamPulseApp(
        notificationService: NotificationService(
          FlutterLocalNotificationsPlugin(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    directorio = await Directory.systemTemp.createTemp('dreampulse_e2e_');
    await abrirCajas();
    await Hive.box<Map<dynamic, dynamic>>(
      'ajustes',
    ).put('datosInicialesCargados', {'valor': true});
  });

  tearDown(() async {
    await Hive.close();
    await directorio.delete(recursive: true);
  });

  testWidgets('registra una noche y la conserva tras cerrar y reabrir Hive', (
    tester,
  ) async {
    await iniciarApp(tester);
    expect(find.text('Inicia sesión para continuar'), findsOneWidget);

    final usuario = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.labelText == 'Usuario',
    );
    final contrasena = find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.labelText == 'Contraseña',
    );
    await tester.enterText(usuario, 'demo');
    await tester.enterText(contrasena, 'SuenoSeguro2026!');
    await tester.tap(find.text('Iniciar sesión'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Registrar'));
    await tester.pumpAndSettle();
    expect(find.text('8h 00m'), findsOneWidget);
    expect(find.text('4 / 5'), findsOneWidget);
    await tester.ensureVisible(find.text('Guardar registro'));
    await tester.tap(find.text('Guardar registro'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();
    if (DateTime.now().day == 1) {
      await tester.tap(find.byTooltip('Mes anterior'));
      await tester.pumpAndSettle();
    }
    expect(find.text('23:00 → 07:00 · 8h 00m'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(4));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await Hive.close();
    await abrirCajas();
    await iniciarApp(tester);

    await tester.tap(find.text('Historial'));
    await tester.pumpAndSettle();
    if (DateTime.now().day == 1) {
      await tester.tap(find.byTooltip('Mes anterior'));
      await tester.pumpAndSettle();
    }
    expect(find.text('23:00 → 07:00 · 8h 00m'), findsOneWidget);
    expect(find.byIcon(Icons.star_rounded), findsNWidgets(4));
  });
}
