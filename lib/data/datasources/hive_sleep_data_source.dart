import 'package:hive/hive.dart';

import '../../domain/entities/registro_sueno.dart';

class HiveSleepDataSource {
  HiveSleepDataSource(this._box, {this.userIdProvider});
  final Box<Map<dynamic, dynamic>> _box;
  final String? Function()? userIdProvider;

  List<RegistroSueno> obtenerTodos() {
    final userId = userIdProvider?.call();
    return _box.values
        .map(RegistroSueno.fromMap)
        .where(
          (registro) => userId == null
              ? registro.ownerId == null
              : registro.ownerId == userId,
        )
        .toList()
      ..sort((a, b) => b.inicio.compareTo(a.inicio));
  }

  Future<void> guardar(RegistroSueno registro) =>
      _box.put(registro.id, registro.toMap());

  Future<void> eliminar(String id) => _box.delete(id);
}
