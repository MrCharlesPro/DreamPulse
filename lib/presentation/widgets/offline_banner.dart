import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

class OfflineBanner extends StatefulWidget {
  const OfflineBanner({required this.child, super.key});

  final Widget child;

  @override
  State<OfflineBanner> createState() => _OfflineBannerState();
}

class _OfflineBannerState extends State<OfflineBanner> {
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _isOffline = false;

  @override
  void initState() {
    super.initState();
    _subscription = Connectivity().onConnectivityChanged.listen(
      _updateConnectivity,
      onError: _reportConnectivityError,
    );
    unawaited(_loadConnectivity());
  }

  Future<void> _loadConnectivity() async {
    try {
      _updateConnectivity(await Connectivity().checkConnectivity());
    } catch (error, stackTrace) {
      _reportConnectivityError(error, stackTrace);
    }
  }

  void _updateConnectivity(List<ConnectivityResult> results) {
    final isOffline = !results.any(
      (result) => result != ConnectivityResult.none,
    );
    if (mounted && isOffline != _isOffline) {
      setState(() => _isOffline = isOffline);
    }
  }

  void _reportConnectivityError(Object error, StackTrace stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'DreamPulse',
        context: ErrorDescription('al detectar la conexión de red'),
      ),
    );
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (_isOffline)
        Material(
          color: Theme.of(context).colorScheme.errorContainer,
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              width: double.infinity,
              child: Semantics(
                liveRegion: true,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.cloud_off_outlined, size: 18),
                      SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Sin conexión. Tus datos locales siguen disponibles.',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      Expanded(child: widget.child),
    ],
  );
}
