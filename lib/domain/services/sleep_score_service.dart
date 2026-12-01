import 'dart:math' as math;

import '../entities/puntaje_sueno.dart';
import '../entities/registro_sueno.dart';

class SleepScoreService {
  const SleepScoreService();

  PuntajeSueno calcular({
    required RegistroSueno registro,
    required double metaHoras,
    required List<RegistroSueno> recientes,
  }) {
    final metaMinutos = metaHoras * 60;
    final proporcion = metaMinutos <= 0
        ? 0.0
        : math.min(registro.duracion.inMinutes / metaMinutos, 1.0);
    final duracion = (proporcion * 60).round();
    final calidad = (registro.calidad / 5 * 40).round();
    final total = (proporcion * 60 + registro.calidad / 5 * 40).round();
    return PuntajeSueno(
      total: total.clamp(0, 100),
      duracion: duracion,
      calidad: calidad,
      regularidad: 0,
    );
  }
}
