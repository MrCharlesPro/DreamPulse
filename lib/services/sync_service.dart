import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../domain/entities/registro_sueno.dart';
import '../domain/entities/usuario.dart';
import '../domain/repositories/sleep_repository.dart';
import 'simulated_wearable_service.dart';
import 'wearable_service.dart';

class SyncService extends ChangeNotifier {
  SyncService(
    this._wearable,
    this._sleepRepository, {
    this.client,
    this.readingsBox,
    this.deletionsBox,
    this.profileBox,
    this.sleepBox,
    this.onRemoteChanged,
  }) {
    if (client != null) {
      _connectivitySubscription = Connectivity().onConnectivityChanged.listen(
        (results) {
          if (results.any((result) => result != ConnectivityResult.none)) {
            unawaited(syncAll());
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          _lastError = 'No se pudo detectar la conexión: $error';
          notifyListeners();
        },
      );
    }
  }

  final WearableService _wearable;
  final SleepRepository _sleepRepository;
  final SupabaseClient? client;
  final Box<Map<dynamic, dynamic>>? readingsBox;
  final Box<Map<dynamic, dynamic>>? deletionsBox;
  final Box<Map<dynamic, dynamic>>? profileBox;
  final Box<Map<dynamic, dynamic>>? sleepBox;
  final VoidCallback? onRemoteChanged;
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  RealtimeChannel? _channel;
  bool _syncing = false;
  bool _disposed = false;
  DateTime? _lastSyncedAt;
  String? _lastError;
  final _uuid = const Uuid();

  DateTime? get lastSyncedAt => _lastSyncedAt;
  String? get lastError => _lastError;
  bool get syncing => _syncing;
  int get pendingCount {
    final uid = _userId;
    if (uid == null) return 0;
    final records = _pendingSleepCount(uid);
    final readings =
        readingsBox?.values
            .where(
              (reading) =>
                  reading['ownerId'] == uid && reading['synced'] != true,
            )
            .length ??
        0;
    final deletions =
        deletionsBox?.values
            .where((deletion) => deletion['ownerId'] == uid)
            .length ??
        0;
    final profilePending = profileBox?.get(uid)?['syncPending'] == true ? 1 : 0;
    return records + readings + deletions + profilePending;
  }

  String? get _userId => client?.auth.currentUser?.id;

  Future<int> sincronizar([WearableService? wearable]) async {
    final fuente = wearable ?? _wearable;
    final noches = await fuente.leerSueno();
    final existentes = await _sleepRepository.obtenerTodos();
    final fechas = existentes
        .map((registro) => _claveFecha(registro.fecha))
        .toSet();
    var sincronizados = 0;
    for (final noche in noches) {
      if (!fechas.add(_claveFecha(noche.fin))) continue;
      await _sleepRepository.guardar(
        RegistroSueno(
          id: _uuid.v4(),
          inicio: noche.inicio,
          fin: noche.fin,
          calidad: noche.calidad.clamp(1, 5).toInt(),
          origen: fuente is SimulatedWearableService
              ? OrigenRegistro.simulado
              : OrigenRegistro.automatico,
        ),
      );
      sincronizados++;
    }
    return sincronizados;
  }

  Future<void> iniciarSesion() async {
    final uid = _userId;
    if (uid == null || client == null) return;
    await cancelarRealtime();
    _channel = client!
        .channel('dp-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'sleep_logs',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: uid,
          ),
          callback: (_) => unawaited(_pullForRealtime()),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'wearable_readings',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: uid,
          ),
          callback: (_) => unawaited(_pullForRealtime()),
        )
        .subscribe();
    unawaited(syncAll());
  }

  Future<void> cancelarRealtime() async {
    final channel = _channel;
    _channel = null;
    if (channel != null) await channel.unsubscribe();
  }

  Future<void> _pullForRealtime() async {
    try {
      await pullRemote();
    } catch (error) {
      _lastError = _mensajeError(error);
      _notify();
    }
  }

  Future<void> syncAll() async {
    if (client == null || _userId == null || _syncing) return;
    _syncing = true;
    _lastError = null;
    notifyListeners();
    try {
      await pushPending();
      await pullRemote();
      _lastSyncedAt = DateTime.now();
    } catch (error) {
      _lastError = _mensajeError(error);
    } finally {
      _syncing = false;
      _notify();
    }
  }

  Future<int?> averageHeartRateSince(DateTime since) async {
    final uid = _userId;
    final localReadings = readingsBox;
    if (uid == null || localReadings == null) return null;
    final readings = localReadings.values
        .where((reading) {
          final recordedAt = DateTime.tryParse(
            reading['recorded_at'] as String? ?? '',
          );
          return reading['ownerId'] == uid &&
              recordedAt != null &&
              !recordedAt.isBefore(since) &&
              reading['heart_rate'] is num;
        })
        .map((reading) => (reading['heart_rate'] as num).toInt())
        .toList();
    if (readings.isEmpty) return null;
    return (readings.reduce((a, b) => a + b) / readings.length).round();
  }

  Future<void> pushPending() async {
    final client = this.client;
    final uid = _userId;
    if (client == null || uid == null) return;

    await _pushPendingDeletes(client, uid);
    final records = await _sleepRepository.obtenerTodos();
    for (final registro in records.where((item) => !item.synced)) {
      if (!_esRegistroValido(registro)) {
        _lastError =
            'Hay un registro pendiente con duración o calidad no válida.';
        continue;
      }
      final payload = <String, Object?>{
        'user_id': uid,
        'sleep_date': _claveFecha(registro.fecha),
        'bedtime': registro.inicio.toUtc().toIso8601String(),
        'wake_time': registro.fin.toUtc().toIso8601String(),
        'quality': registro.calidad,
        'mood': null,
        'notes': registro.notas.isEmpty ? null : registro.notas,
        'source': _remoteSource(registro.origen),
        'avg_heart_rate': registro.avgHeartRate,
      };
      if (registro.remoteId != null) payload['id'] = registro.remoteId;
      final saved = await client
          .from('sleep_logs')
          .upsert(payload, onConflict: 'user_id,sleep_date')
          .select()
          .single();
      await _sleepRepository.guardar(
        registro.copyWith(
          remoteId: saved['id'] as String,
          synced: true,
          updatedAt: DateTime.tryParse(saved['updated_at'] as String? ?? ''),
        ),
      );
    }
    await flushReadings(force: true);
    await _pushProfile(client, uid);
  }

  Future<void> pullRemote() async {
    final client = this.client;
    final uid = _userId;
    if (client == null || uid == null) return;

    final rows = await client.from('sleep_logs').select().eq('user_id', uid);
    final local = await _sleepRepository.obtenerTodos();
    final localByDate = {
      for (final record in local) _claveFecha(record.fecha): record,
    };
    final remoteIds = <String>{};
    for (final row in rows) {
      remoteIds.add(row['id'] as String);
      final remoteDate = DateTime.parse(row['wake_time'] as String).toLocal();
      final localRecord =
          localByDate[_claveFecha(remoteDate)] ??
          local.where((item) => item.remoteId == row['id']).firstOrNull;
      final remote = _registroRemoto(row, uid, localRecord);
      if (localRecord == null ||
          _ultimaModificacion(
            remote,
          ).isAfter(_ultimaModificacion(localRecord))) {
        await _sleepRepository.guardar(remote);
      }
    }
    for (final record in local.where(
      (item) =>
          item.synced &&
          item.remoteId != null &&
          !remoteIds.contains(item.remoteId),
    )) {
      await _sleepRepository.eliminar(record.id);
    }
    await _pullReadings(client, uid);
    await _pullProfile(client, uid);
    onRemoteChanged?.call();
    _notify();
  }

  Future<void> eliminarRegistro(String id) async {
    final uid = _userId;
    final existing = (await _sleepRepository.obtenerTodos())
        .where((registro) => registro.id == id)
        .firstOrNull;
    final ownerId = uid ?? existing?.ownerId;
    if (ownerId != null && existing?.remoteId != null) {
      final key = '${ownerId}_${existing!.remoteId}';
      await deletionsBox?.put(key, {
        'ownerId': ownerId,
        'remoteId': existing.remoteId,
      });
    }
    await _sleepRepository.eliminar(id);
    if (uid != null && client != null) {
      try {
        await _pushPendingDeletes(client!, uid);
      } catch (error) {
        _lastError = _mensajeError(error);
      }
    }
    _notify();
  }

  Future<void> guardarPerfil(Usuario usuario) async {
    final client = this.client;
    final uid = _userId;
    if (client == null || uid == null) return;
    try {
      await client
          .from('profiles')
          .update({
            'display_name': usuario.nombre,
            'goal_hours': usuario.metaHoras,
            'target_bedtime': usuario.horaIdeal,
            'target_wake': usuario.horaDespertar,
          })
          .eq('id', uid);
      await _setProfilePending(uid, false);
      _lastError = null;
    } catch (error) {
      await _setProfilePending(uid, true);
      _lastError = _mensajeError(error);
    }
    _notify();
  }

  Future<void> _pushProfile(SupabaseClient client, String uid) async {
    final storedProfile = profileBox?.get(uid);
    if (storedProfile == null) return;
    final usuario = Usuario.fromMap(storedProfile);
    await client
        .from('profiles')
        .update({
          'display_name': usuario.nombre,
          'goal_hours': usuario.metaHoras,
          'target_bedtime': usuario.horaIdeal,
          'target_wake': usuario.horaDespertar,
        })
        .eq('id', uid);
    await _setProfilePending(uid, false);
  }

  Future<void> _setProfilePending(String uid, bool pending) async {
    final box = profileBox;
    final profile = box?.get(uid);
    if (box == null || profile == null) return;
    await box.put(uid, {...profile, 'syncPending': pending});
  }

  Future<void> agregarLecturaWearable({
    required int heartRate,
    required double movement,
    required int spo2,
    required String deviceName,
  }) async {
    final uid = _userId;
    final box = readingsBox;
    if (uid == null || box == null) return;
    final id = _uuid.v4();
    await box.put(id, {
      'id': id,
      'ownerId': uid,
      'recorded_at': DateTime.now().toUtc().toIso8601String(),
      'heart_rate': heartRate,
      'movement': movement,
      'spo2': spo2,
      'device_name': deviceName,
      'source': 'wearable',
      'synced': false,
    });
    if (_pendingReadingCount(uid) >= 20) {
      unawaited(flushReadings(force: true));
    }
    _notify();
  }

  Future<void> flushReadings({bool force = false}) async {
    final client = this.client;
    final uid = _userId;
    final box = readingsBox;
    if (client == null || uid == null || box == null) return;
    final pending = box.values
        .where(
          (reading) => reading['ownerId'] == uid && reading['synced'] != true,
        )
        .toList();
    if (pending.isEmpty || (!force && pending.length < 20)) return;
    final payload = pending
        .map(
          (reading) => {
            'id': reading['id'],
            'user_id': uid,
            'recorded_at': reading['recorded_at'],
            'heart_rate': reading['heart_rate'],
            'movement': reading['movement'],
            'spo2': reading['spo2'],
            'device_name': reading['device_name'],
            'source': 'wearable',
          },
        )
        .toList();
    await client.from('wearable_readings').insert(payload);
    for (final reading in pending) {
      final id = reading['id'] as String;
      await box.put(id, {...reading, 'synced': true});
    }
    _notify();
  }

  Future<void> _pushPendingDeletes(SupabaseClient client, String uid) async {
    final box = deletionsBox;
    if (box == null) return;
    for (final key in box.keys.toList()) {
      final item = box.get(key);
      if (item?['ownerId'] != uid) continue;
      final remoteId = item?['remoteId'];
      if (remoteId is! String) continue;
      await client
          .from('sleep_logs')
          .delete()
          .eq('id', remoteId)
          .eq('user_id', uid);
      await box.delete(key);
    }
  }

  Future<void> _pullReadings(SupabaseClient client, String uid) async {
    final box = readingsBox;
    if (box == null) return;
    final rows = await client
        .from('wearable_readings')
        .select()
        .eq('user_id', uid);
    for (final row in rows) {
      final id = row['id'] as String;
      final local = box.get(id);
      final localPending = local != null && local['synced'] != true;
      if (!localPending) {
        await box.put(id, {...row, 'id': id, 'ownerId': uid, 'synced': true});
      }
    }
  }

  Future<void> _pullProfile(SupabaseClient client, String uid) async {
    final box = profileBox;
    if (box == null) return;
    final row = await client
        .from('profiles')
        .select()
        .eq('id', uid)
        .maybeSingle();
    if (row == null) return;
    final previo = box.get(uid) ?? Usuario.inicial().toMap();
    final usuario = Usuario(
      nombre:
          row['display_name'] as String? ??
          client.auth.currentUser?.email?.split('@').first ??
          'Usuario',
      edad: (previo['edad'] as num?)?.toInt() ?? 25,
      metaHoras: (row['goal_hours'] as num?)?.toDouble() ?? 8,
      horaIdeal: _hora(row['target_bedtime'] as String?, '22:30'),
      horaDespertar: _hora(row['target_wake'] as String?, '06:30'),
    );
    await box.put(uid, usuario.toMap());
  }

  RegistroSueno _registroRemoto(
    Map<String, dynamic> row,
    String uid,
    RegistroSueno? existente,
  ) {
    final comienzo = DateTime.parse(row['bedtime'] as String).toLocal();
    final fin = DateTime.parse(row['wake_time'] as String).toLocal();
    final remotoId = row['id'] as String;
    return RegistroSueno(
      id: existente?.id ?? remotoId,
      remoteId: remotoId,
      ownerId: uid,
      synced: true,
      updatedAt: DateTime.tryParse(row['updated_at'] as String? ?? ''),
      inicio: comienzo,
      fin: fin,
      calidad: (row['quality'] as num?)?.toInt() ?? 3,
      origen: row['source'] == 'wearable'
          ? OrigenRegistro.automatico
          : OrigenRegistro.manual,
      notas: row['notes'] as String? ?? '',
      avgHeartRate: (row['avg_heart_rate'] as num?)?.toInt(),
    );
  }

  bool _esRegistroValido(RegistroSueno registro) =>
      registro.duracion >= const Duration(minutes: 30) &&
      registro.duracion <= const Duration(hours: 20) &&
      registro.calidad >= 1 &&
      registro.calidad <= 5;

  DateTime _ultimaModificacion(RegistroSueno registro) =>
      registro.updatedAt ?? DateTime.fromMillisecondsSinceEpoch(0);

  int _pendingSleepCount(String uid) =>
      sleepBox?.values
          .where(
            (record) => record['ownerId'] == uid && record['synced'] != true,
          )
          .length ??
      0;

  int _pendingReadingCount(String uid) =>
      readingsBox?.values
          .where(
            (reading) => reading['ownerId'] == uid && reading['synced'] != true,
          )
          .length ??
      0;

  String _remoteSource(OrigenRegistro source) =>
      source == OrigenRegistro.automatico || source == OrigenRegistro.simulado
      ? 'wearable'
      : 'app';

  String _claveFecha(DateTime fecha) =>
      '${fecha.year.toString().padLeft(4, '0')}-${fecha.month.toString().padLeft(2, '0')}-${fecha.day.toString().padLeft(2, '0')}';

  String _hora(String? value, String fallback) =>
      value == null ? fallback : value.substring(0, 5);

  String _mensajeError(Object error) {
    if (error is SocketException || error is TimeoutException) {
      return 'Sin conexión. Los cambios se guardarán para sincronizar después.';
    }
    return 'No se pudo sincronizar: $error';
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_connectivitySubscription?.cancel());
    unawaited(cancelarRealtime());
    super.dispose();
  }
}
