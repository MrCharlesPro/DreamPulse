import 'package:hive/hive.dart';

import '../../domain/entities/usuario.dart';
import '../../domain/repositories/profile_repository.dart';

class HiveProfileRepository implements ProfileRepository {
  HiveProfileRepository(this._box, {this.userIdProvider});
  final Box<Map<dynamic, dynamic>> _box;
  final String? Function()? userIdProvider;

  String get _key => userIdProvider?.call() ?? 'usuario';

  @override
  Future<Usuario> obtener() async {
    final datos = _box.get(_key);
    return datos == null ? Usuario.inicial() : Usuario.fromMap(datos);
  }

  @override
  Future<void> guardar(Usuario usuario) => _box.put(_key, usuario.toMap());
}
