import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/repositories/auth_session_repository.dart';
import '../../domain/services/authentication_service.dart';

class AuthController extends ChangeNotifier {
  AuthController(
    this._authenticationService,
    this._sessionRepository, {
    this.client,
    this.onSignedIn,
    this.onSignedOut,
  });

  static const maxIntentos = 5;
  static const duracionBloqueo = Duration(seconds: 30);

  final AuthenticationService _authenticationService;
  final AuthSessionRepository _sessionRepository;
  final SupabaseClient? client;
  final Future<void> Function()? onSignedIn;
  final Future<void> Function()? onSignedOut;
  Timer? _temporizadorBloqueo;
  DateTime? _bloqueadoHasta;
  int _intentosFallidos = 0;
  bool _inicializando = true;
  bool _autenticado = false;
  bool _procesando = false;
  String? _error;
  String? _errorSesion;

  bool get inicializando => _inicializando;
  bool get autenticado => _autenticado;
  bool get procesando => _procesando;
  String? get error => _error;
  String? get errorSesion => _errorSesion;
  String? get correo => client?.auth.currentUser?.email;
  int get segundosBloqueo {
    final restante =
        _bloqueadoHasta?.difference(DateTime.now()).inMilliseconds ?? 0;
    return (restante / 1000).ceil().clamp(0, duracionBloqueo.inSeconds);
  }

  void limpiarError() {
    _error = null;
    notifyListeners();
  }

  Future<void> cargarSesion() async {
    _inicializando = true;
    _error = null;
    _errorSesion = null;
    notifyListeners();
    try {
      if (client != null) {
        _autenticado = client!.auth.currentSession != null;
        if (_autenticado) await onSignedIn?.call();
      } else {
        _autenticado = await _sessionRepository.tieneSesion();
      }
    } catch (_) {
      _autenticado = false;
      _errorSesion = 'No se pudo verificar la sesión. Intenta de nuevo.';
    } finally {
      _inicializando = false;
      notifyListeners();
    }
  }

  Future<bool> iniciarSesion({
    required String usuario,
    required String contrasena,
  }) async {
    if (_procesando || _actualmenteBloqueado) return false;
    _procesando = true;
    _error = null;
    notifyListeners();
    try {
      if (client != null) {
        if (usuario.trim().isEmpty || !usuario.contains('@')) {
          _error = 'Escribe un correo electrónico válido.';
          return false;
        }
        if (contrasena.length < 6) {
          _error = 'La contraseña debe tener al menos 6 caracteres.';
          return false;
        }
        await client!.auth.signInWithPassword(
          email: usuario.trim(),
          password: contrasena,
        );
        _autenticado = true;
        await onSignedIn?.call();
        _error = null;
        return true;
      }
      if (!_authenticationService.autenticar(
        usuario: usuario,
        contrasena: contrasena,
      )) {
        _registrarIntentoFallido();
        _error = 'Credenciales inválidas';
        return false;
      }
      try {
        await _sessionRepository.guardarSesion();
      } catch (_) {
        _error = 'No se pudo iniciar sesión. Intenta de nuevo.';
        return false;
      }
      _autenticado = true;
      _intentosFallidos = 0;
      _error = null;
      return true;
    } catch (error) {
      _error = _traducirError(error);
      return false;
    } finally {
      _procesando = false;
      notifyListeners();
    }
  }

  Future<bool> registrar({
    required String nombre,
    required String correo,
    required String contrasena,
  }) async {
    if (_procesando) return false;
    _procesando = true;
    _error = null;
    notifyListeners();
    try {
      if (client == null) {
        _error = 'El registro requiere conexión con Supabase.';
        return false;
      }
      if (nombre.trim().isEmpty) {
        _error = 'Escribe tu nombre.';
        return false;
      }
      if (!correo.trim().contains('@')) {
        _error = 'Escribe un correo electrónico válido.';
        return false;
      }
      if (contrasena.length < 6) {
        _error = 'La contraseña debe tener al menos 6 caracteres.';
        return false;
      }
      final response = await client!.auth.signUp(
        email: correo.trim(),
        password: contrasena,
        data: {'display_name': nombre.trim()},
      );
      if (response.session == null) {
        _error =
            'Cuenta creada. Revisa tu correo para confirmar la dirección e iniciar sesión.';
        return false;
      }
      _autenticado = true;
      await onSignedIn?.call();
      _error = null;
      return true;
    } catch (error) {
      _error = _traducirError(error);
      return false;
    } finally {
      _procesando = false;
      notifyListeners();
    }
  }

  Future<bool> cerrarSesion() async {
    _procesando = true;
    _error = null;
    notifyListeners();
    try {
      if (client != null) {
        await client!.auth.signOut();
        await onSignedOut?.call();
      } else {
        await _sessionRepository.cerrarSesion();
      }
      _autenticado = false;
      _intentosFallidos = 0;
      _bloqueadoHasta = null;
      _temporizadorBloqueo?.cancel();
      _temporizadorBloqueo = null;
      return true;
    } catch (_) {
      _error = 'No se pudo cerrar la sesión. Intenta de nuevo.';
      return false;
    } finally {
      _procesando = false;
      notifyListeners();
    }
  }

  bool get _actualmenteBloqueado => segundosBloqueo > 0;

  String _traducirError(Object error) {
    final mensaje = error.toString().toLowerCase();
    if (mensaje.contains('invalid login credentials') ||
        mensaje.contains('invalid_credentials')) {
      return 'Correo o contraseña incorrectos.';
    }
    if (mensaje.contains('user already registered') ||
        mensaje.contains('already registered')) {
      return 'Este correo ya está registrado.';
    }
    if (mensaje.contains('email not confirmed')) {
      return 'Confirma tu correo antes de iniciar sesión.';
    }
    if (mensaje.contains('socketexception') ||
        mensaje.contains('failed host lookup') ||
        mensaje.contains('network')) {
      return 'No hay conexión. Revisa tu internet e inténtalo de nuevo.';
    }
    if (error is AuthException) return error.message;
    return 'No se pudo completar la autenticación. Inténtalo de nuevo.';
  }

  void _registrarIntentoFallido() {
    _intentosFallidos++;
    if (_intentosFallidos < maxIntentos) return;

    _intentosFallidos = 0;
    _bloqueadoHasta = DateTime.now().add(duracionBloqueo);
    _temporizadorBloqueo?.cancel();
    _temporizadorBloqueo = Timer.periodic(const Duration(seconds: 1), (_) {
      if (segundosBloqueo == 0) {
        _temporizadorBloqueo?.cancel();
        _temporizadorBloqueo = null;
        _bloqueadoHasta = null;
      }
      notifyListeners();
    });
  }

  @override
  void dispose() {
    _temporizadorBloqueo?.cancel();
    super.dispose();
  }
}
