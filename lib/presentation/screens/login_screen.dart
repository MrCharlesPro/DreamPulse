import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/constants/app_constants.dart';
import '../../core/widgets/boton_degradado.dart';
import '../../domain/services/login_validator.dart';
import '../controllers/auth_controller.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _usuario = TextEditingController();
  final _contrasena = TextEditingController();
  final _nombre = TextEditingController();
  bool _mostrarContrasena = false;
  bool _registrando = false;

  @override
  void dispose() {
    _usuario.dispose();
    _contrasena.dispose();
    _nombre.dispose();
    super.dispose();
  }

  Future<void> _iniciarSesion() async {
    final controlador = context.read<AuthController>();
    final concedido = _registrando
        ? await controlador.registrar(
            nombre: _nombre.text,
            correo: _usuario.text,
            contrasena: _contrasena.text,
          )
        : await controlador.iniciarSesion(
            usuario: _usuario.text,
            contrasena: _contrasena.text,
          );
    _contrasena.clear();
    if (!mounted) return;
    if (concedido) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_registrando ? 'Cuenta creada' : 'Sesión iniciada'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controlador = context.watch<AuthController>();
    final tema = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.nightlight_round,
                    size: 64,
                    color: AppConstants.coral,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'DreamPulse',
                    textAlign: TextAlign.center,
                    style: tema.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _registrando
                        ? 'Crea tu cuenta de DreamPulse'
                        : 'Inicia sesión para continuar',
                    textAlign: TextAlign.center,
                    style: tema.textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 28),
                  if (_registrando) ...[
                    TextField(
                      controller: _nombre,
                      enabled: !controlador.procesando,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Nombre',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  TextField(
                    controller: _usuario,
                    enabled:
                        !controlador.procesando &&
                        controlador.segundosBloqueo == 0,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    inputFormatters: [
                      FilteringTextInputFormatter.singleLineFormatter,
                      LengthLimitingTextInputFormatter(254),
                    ],
                    maxLength: 254,
                    decoration: const InputDecoration(
                      labelText: 'Correo electrónico',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _contrasena,
                    enabled:
                        !controlador.procesando &&
                        controlador.segundosBloqueo == 0,
                    obscureText: !_mostrarContrasena,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    inputFormatters: [
                      FilteringTextInputFormatter.singleLineFormatter,
                      LengthLimitingTextInputFormatter(
                        LoginValidator.longitudMaximaContrasena,
                      ),
                    ],
                    maxLength: LoginValidator.longitudMaximaContrasena,
                    onSubmitted: (_) => _iniciarSesion(),
                    decoration: InputDecoration(
                      labelText: 'Contraseña',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        tooltip: _mostrarContrasena
                            ? 'Ocultar contraseña'
                            : 'Mostrar contraseña',
                        onPressed: () => setState(
                          () => _mostrarContrasena = !_mostrarContrasena,
                        ),
                        icon: Icon(
                          _mostrarContrasena
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (controlador.error != null ||
                      controlador.segundosBloqueo > 0)
                    Semantics(
                      liveRegion: true,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          controlador.segundosBloqueo > 0
                              ? 'Demasiados intentos. Intenta de nuevo en ${controlador.segundosBloqueo} s.'
                              : controlador.error!,
                          textAlign: TextAlign.center,
                          style: tema.textTheme.bodyMedium?.copyWith(
                            color: tema.colorScheme.error,
                          ),
                        ),
                      ),
                    ),
                  BotonDegradado(
                    onPressed:
                        controlador.procesando ||
                            controlador.segundosBloqueo > 0
                        ? null
                        : _iniciarSesion,
                    icon: controlador.procesando
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.login),
                    label: Text(
                      _registrando ? 'Crear cuenta' : 'Iniciar sesión',
                    ),
                  ),
                  TextButton(
                    onPressed: controlador.procesando
                        ? null
                        : () => setState(() {
                            _registrando = !_registrando;
                            controlador.limpiarError();
                          }),
                    child: Text(
                      _registrando
                          ? '¿Ya tienes cuenta? Inicia sesión'
                          : '¿No tienes cuenta? Regístrate',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
