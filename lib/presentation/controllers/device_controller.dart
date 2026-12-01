import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../domain/entities/dispositivo.dart';
import '../../services/ble_wearable_service.dart';
import '../../services/simulated_wearable_service.dart';
import '../../services/sync_service.dart';
import '../../services/wearable_service.dart';

class DeviceController extends ChangeNotifier {
  DeviceController({
    required this._bleService,
    required this._simulatedService,
    required this.syncService,
  }) {
    _usarSimulado(true);
  }

  final BleWearableService _bleService;
  final SimulatedWearableService _simulatedService;
  final SyncService syncService;
  late WearableService _servicio;
  final List<Dispositivo> _dispositivos = [];
  final _random = Random();
  Timer? _lecturasTimer;
  EstadoDispositivo _estado = EstadoDispositivo.desconectado;
  String? _error;
  bool _simulado = true;

  List<Dispositivo> get dispositivos => List.unmodifiable(_dispositivos);
  EstadoDispositivo get estado => _estado;
  String? get error => _error;
  bool get simulado => _simulado;
  bool get conectado => _estado == EstadoDispositivo.conectado;

  void _usarSimulado(bool simulado) {
    _simulado = simulado;
    _servicio = simulado ? _simulatedService : _bleService;
  }

  Future<void> seleccionarModo(bool simulado) async {
    _detenerLecturas();
    if (conectado) await _servicio.desconectar();
    _dispositivos.clear();
    _estado = EstadoDispositivo.desconectado;
    _error = null;
    _usarSimulado(simulado);
    notifyListeners();
  }

  Future<void> buscar() async {
    _estado = EstadoDispositivo.buscando;
    _error = null;
    _dispositivos.clear();
    notifyListeners();
    try {
      await for (final encontrados in _servicio.buscar()) {
        _dispositivos
          ..clear()
          ..addAll(encontrados);
        notifyListeners();
      }
      if (_dispositivos.isEmpty) _estado = EstadoDispositivo.desconectado;
    } catch (error) {
      _estado = EstadoDispositivo.error;
      _error = error.toString();
    }
    notifyListeners();
  }

  Future<void> conectar(Dispositivo dispositivo) async {
    try {
      await _servicio.conectar(dispositivo);
      _estado = EstadoDispositivo.conectado;
      _error = null;
      _iniciarLecturas(dispositivo.nombre);
    } catch (error) {
      _estado = EstadoDispositivo.error;
      _error = error.toString();
    }
    notifyListeners();
  }

  Future<void> desconectar() async {
    _detenerLecturas();
    try {
      await _servicio.desconectar();
      _estado = EstadoDispositivo.desconectado;
    } catch (error) {
      _estado = EstadoDispositivo.error;
      _error = error.toString();
    }
    notifyListeners();
  }

  Future<int> sincronizar() async {
    try {
      return await syncService.sincronizar(_servicio);
    } catch (error) {
      _error = error.toString();
      notifyListeners();
      rethrow;
    }
  }

  void _iniciarLecturas(String deviceName) {
    _detenerLecturas();
    if (!_simulado) return;
    _lecturasTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      unawaited(_registrarLectura(deviceName));
    });
  }

  Future<void> _registrarLectura(String deviceName) async {
    try {
      await syncService.agregarLecturaWearable(
        heartRate: 55 + _random.nextInt(36),
        movement: _random.nextDouble() * 2,
        spo2: 94 + _random.nextInt(7),
        deviceName: deviceName,
      );
      await syncService.flushReadings(force: true);
    } catch (error) {
      _error = 'No se pudo guardar la lectura del wearable: $error';
      notifyListeners();
    }
  }

  void _detenerLecturas() {
    _lecturasTimer?.cancel();
    _lecturasTimer = null;
  }

  @override
  void dispose() {
    _detenerLecturas();
    super.dispose();
  }
}
