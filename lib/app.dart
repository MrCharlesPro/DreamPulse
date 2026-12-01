import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'core/theme/app_theme.dart';
import 'data/datasources/hive_sleep_data_source.dart';
import 'data/datasources/mock_sleep_data_source.dart';
import 'data/repositories/hive_profile_repository.dart';
import 'data/repositories/hive_sleep_repository.dart';
import 'data/repositories/hive_auth_session_repository.dart';
import 'domain/services/authentication_service.dart';
import 'presentation/controllers/auth_controller.dart';
import 'presentation/controllers/profile_controller.dart';
import 'presentation/controllers/device_controller.dart';
import 'presentation/controllers/export_controller.dart';
import 'presentation/controllers/history_controller.dart';
import 'presentation/controllers/settings_controller.dart';
import 'presentation/controllers/sleep_controller.dart';
import 'presentation/controllers/stats_controller.dart';
import 'presentation/screens/auth_gate.dart';
import 'presentation/widgets/offline_banner.dart';
import 'domain/services/estadisticas_service.dart';
import 'domain/services/achievement_service.dart';
import 'domain/services/monthly_sleep_service.dart';
import 'domain/services/recomendaciones_service.dart';
import 'domain/services/sleep_insight_service.dart';
import 'domain/services/sleep_score_service.dart';
import 'services/ble_wearable_service.dart';
import 'services/notification_service.dart';
import 'services/export_service.dart';
import 'services/simulated_wearable_service.dart';
import 'services/sync_service.dart';

class DreamPulseApp extends StatelessWidget {
  const DreamPulseApp({super.key, required this.notificationService});
  final NotificationService notificationService;

  @override
  Widget build(BuildContext context) {
    final ajustes = Hive.box<Map<dynamic, dynamic>>('ajustes');
    final client = Supabase.instance.client;
    String? usuarioActivo() => client.auth.currentUser?.id;
    final sleepRepository = HiveSleepRepository(
      HiveSleepDataSource(
        Hive.box<Map<dynamic, dynamic>>('registros'),
        userIdProvider: usuarioActivo,
      ),
      MockSleepDataSource(),
      ajustes,
      userIdProvider: usuarioActivo,
    );
    final profileRepository = HiveProfileRepository(
      Hive.box<Map<dynamic, dynamic>>('perfil'),
      userIdProvider: usuarioActivo,
    );
    final ble = BleWearableService();
    final simulated = SimulatedWearableService();
    late final SleepController sleepController;
    late final ProfileController profileController;
    final syncService = SyncService(
      simulated,
      sleepRepository,
      client: client,
      readingsBox: Hive.box<Map<dynamic, dynamic>>('lecturasWearable'),
      deletionsBox: Hive.box<Map<dynamic, dynamic>>('borradosPendientes'),
      profileBox: Hive.box<Map<dynamic, dynamic>>('perfil'),
      sleepBox: Hive.box<Map<dynamic, dynamic>>('registros'),
      onRemoteChanged: () {
        unawaited(sleepController.cargar());
        unawaited(profileController.cargar());
      },
    );
    sleepController = SleepController(sleepRepository, ajustes, syncService);
    profileController = ProfileController(profileRepository);
    final deviceController = DeviceController(
      bleService: ble,
      simulatedService: simulated,
      syncService: syncService,
    );
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => AuthController(
            const AuthenticationService(),
            HiveAuthSessionRepository(Hive.box<bool>('sesion')),
            client: client,
            onSignedIn: () async {
              await sleepController.cargar();
              await profileController.cargar();
              await syncService.iniciarSesion();
            },
            onSignedOut: () async {
              await syncService.cancelarRealtime();
              await deviceController.desconectar();
              await sleepController.cargar();
              await profileController.cargar();
            },
          )..cargarSesion(),
        ),
        ChangeNotifierProvider<SyncService>(create: (_) => syncService),
        ChangeNotifierProvider<SleepController>(
          create: (_) => sleepController..cargar(),
        ),
        ChangeNotifierProvider(create: (_) => profileController..cargar()),
        ChangeNotifierProvider(create: (_) => HistoryController()),
        ChangeNotifierProvider(
          create: (_) => StatsController(
            estadisticasService: const EstadisticasService(),
            recomendacionesService: const RecomendacionesService(),
            monthlySleepService: const MonthlySleepService(),
            sleepInsightService: const SleepInsightService(),
            sleepScoreService: const SleepScoreService(),
            achievementService: const AchievementService(),
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => ExportController(ExportService()),
        ),
        ChangeNotifierProvider(create: (_) => deviceController),
        ChangeNotifierProvider(
          create: (_) =>
              SettingsController(ajustes, notificationService)..cargar(),
        ),
      ],
      child: MaterialApp(
        title: 'DreamPulse',
        debugShowCheckedModeBanner: false,
        locale: const Locale('es'),
        supportedLocales: const [Locale('es')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: AppTheme.oscuro(),
        builder: (context, child) => OfflineBanner(
          child: child ?? const SizedBox.shrink(),
        ),
        home: const AuthGate(),
      ),
    );
  }
}
