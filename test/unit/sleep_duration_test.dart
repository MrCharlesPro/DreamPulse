import 'package:dreampulse/core/utils/sleep_utils.dart';
import 'package:dreampulse/domain/entities/registro_sueno.dart';
import 'package:flutter_test/flutter_test.dart';

RegistroSueno registro({
  required DateTime inicio,
  required DateTime fin,
  required int calidad,
}) => RegistroSueno(
  id: 'unit-test',
  inicio: inicio,
  fin: fin,
  calidad: calidad,
  origen: OrigenRegistro.manual,
);

void main() {
  group('registro de una noche de sueño', () {
    test('UT-01 calcula ocho horas de 23:00 a 07:00 con calidad 4', () {
      final inicio = DateTime(2026, 10, 8, 23);
      final fin = DateTime(2026, 10, 9, 7);
      final noche = registro(inicio: inicio, fin: fin, calidad: 4);

      expect(SleepUtils.duracion(inicio, fin), const Duration(hours: 8));
      expect(() => noche.validar(), returnsNormally);
    });

    test('UT-02 calcula una hora de 23:30 a 00:30 con calidad 1', () {
      final inicio = DateTime(2026, 10, 8, 23, 30);
      final fin = DateTime(2026, 10, 8, 0, 30);
      final noche = registro(inicio: inicio, fin: fin, calidad: 1);

      expect(SleepUtils.duracion(inicio, fin), const Duration(hours: 1));
      expect(() => noche.validar(), returnsNormally);
    });

    test('UT-03 rechaza calidades 0 y 6 con error de validación', () {
      for (final calidad in [0, 6]) {
        final noche = registro(
          inicio: DateTime(2026, 10, 8, 23),
          fin: DateTime(2026, 10, 9, 7),
          calidad: calidad,
        );

        expect(() => noche.validar(), throwsA(isA<ArgumentError>()));
      }
    });
  });
}
