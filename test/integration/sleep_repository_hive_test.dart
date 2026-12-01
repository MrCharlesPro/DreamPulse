import 'dart:io';

import 'package:dreampulse/data/datasources/hive_sleep_data_source.dart';
import 'package:dreampulse/data/datasources/mock_sleep_data_source.dart';
import 'package:dreampulse/data/repositories/hive_sleep_repository.dart';
import 'package:dreampulse/domain/entities/registro_sueno.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:mocktail/mocktail.dart';

class _MockSeedDataSource extends Mock implements MockSleepDataSource {}

RegistroSueno registro({
  String id = 'noche-test',
  int calidad = 4,
  String? ownerId,
}) => RegistroSueno(
  id: id,
  inicio: DateTime(2026, 10, 8, 23),
  fin: DateTime(2026, 10, 9, 7),
  calidad: calidad,
  origen: OrigenRegistro.manual,
  ownerId: ownerId,
);

void main() {
  late Directory directorio;
  late Box<Map<dynamic, dynamic>> noches;
  late Box<Map<dynamic, dynamic>> ajustes;
  late _MockSeedDataSource mockSource;
  late HiveSleepRepository repositorio;

  setUp(() async {
    directorio = await Directory.systemTemp.createTemp('dreampulse_hive_');
    Hive.init(directorio.path);
    noches = await Hive.openBox<Map<dynamic, dynamic>>('registros_test');
    ajustes = await Hive.openBox<Map<dynamic, dynamic>>('ajustes_test');
    mockSource = _MockSeedDataSource();
    when(() => mockSource.cargar()).thenAnswer((_) async => <RegistroSueno>[]);
    repositorio = HiveSleepRepository(
      HiveSleepDataSource(noches),
      mockSource,
      ajustes,
    );
  });

  tearDown(() async {
    await Hive.close();
    await directorio.delete(recursive: true);
  });

  test('IT-01 guarda y recupera el registro mediante Hive real', () async {
    final original = registro();

    await repositorio.guardar(original);

    final resultado = await repositorio.obtenerTodos();
    expect(resultado, hasLength(1));
    final actual = Map<String, Object?>.from(resultado.single.toMap())
      ..remove('updatedAt');
    final esperado = Map<String, Object?>.from(original.toMap())
      ..remove('updatedAt');
    expect(actual, esperado);
    expect(resultado.single.updatedAt, isNotNull);
  });

  test('IT-02 rechaza calidad inválida y no altera la caja', () async {
    await noches.put('existente', registro(id: 'existente').toMap());
    final antes = Map<dynamic, dynamic>.from(noches.get('existente')!);
    final invalido = registro(id: 'invalido', calidad: 6);

    await expectLater(
      repositorio.guardar(invalido),
      throwsA(isA<ArgumentError>()),
    );

    expect(noches, hasLength(1));
    expect(noches.get('existente'), equals(antes));
    expect(noches.containsKey('invalido'), isFalse);
  });

  test('IT-03 carga mapas antiguos sin notas ni etiquetas', () async {
    await noches.put('antigua', {
      'id': 'antigua',
      'inicio': '2026-10-08T23:00:00.000',
      'fin': '2026-10-09T07:00:00.000',
      'calidad': 4,
      'origen': 'manual',
    });

    final cargados = await repositorio.obtenerTodos();

    expect(cargados, hasLength(1));
    expect(cargados.single.notas, isEmpty);
    expect(cargados.single.etiquetas, isEmpty);
  });

  test('IT-04 aisla en Hive los registros de cada cuenta', () async {
    await noches.put(
      'usuario-a',
      registro(id: 'usuario-a', ownerId: 'a').toMap(),
    );
    await noches.put(
      'usuario-b',
      registro(id: 'usuario-b', ownerId: 'b').toMap(),
    );

    final fuenteUsuarioA = HiveSleepDataSource(
      noches,
      userIdProvider: () => 'a',
    );
    final fuenteSinSesion = HiveSleepDataSource(noches);

    expect(fuenteUsuarioA.obtenerTodos().map((noche) => noche.id), [
      'usuario-a',
    ]);
    expect(fuenteSinSesion.obtenerTodos(), isEmpty);
  });
}
