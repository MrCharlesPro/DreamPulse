import 'etiqueta_sueno.dart';

enum OrigenRegistro { manual, simulado, automatico }

class RegistroSueno {
  const RegistroSueno({
    required this.id,
    required this.inicio,
    required this.fin,
    required this.calidad,
    required this.origen,
    this.notas = '',
    this.etiquetas = const [],
    this.remoteId,
    this.synced = false,
    this.ownerId,
    this.updatedAt,
    this.avgHeartRate,
  });

  final String id;
  final DateTime inicio;
  final DateTime fin;
  final int calidad;
  final OrigenRegistro origen;
  final String notas;
  final List<EtiquetaSueno> etiquetas;
  final String? remoteId;
  final bool synced;
  final String? ownerId;
  final DateTime? updatedAt;
  final int? avgHeartRate;

  Duration get duracion => fin.difference(inicio);
  DateTime get fecha => DateTime(fin.year, fin.month, fin.day);

  RegistroSueno copyWith({
    String? remoteId,
    bool? synced,
    String? ownerId,
    DateTime? updatedAt,
    int? avgHeartRate,
  }) => RegistroSueno(
    id: id,
    inicio: inicio,
    fin: fin,
    calidad: calidad,
    origen: origen,
    notas: notas,
    etiquetas: etiquetas,
    remoteId: remoteId ?? this.remoteId,
    synced: synced ?? this.synced,
    ownerId: ownerId ?? this.ownerId,
    updatedAt: updatedAt ?? this.updatedAt,
    avgHeartRate: avgHeartRate ?? this.avgHeartRate,
  );

  void validar() {
    if (calidad < 1 || calidad > 5) {
      throw ArgumentError.value(
        calidad,
        'calidad',
        'La calidad debe estar entre 1 y 5.',
      );
    }
  }

  Map<String, Object?> toMap() => {
    'id': id,
    'inicio': inicio.toIso8601String(),
    'fin': fin.toIso8601String(),
    'calidad': calidad,
    'origen': origen.name,
    'notas': notas,
    'etiquetas': etiquetas.map((etiqueta) => etiqueta.name).toList(),
    'remoteId': remoteId,
    'synced': synced,
    'ownerId': ownerId,
    'updatedAt': updatedAt?.toIso8601String(),
    'avgHeartRate': avgHeartRate,
  };

  factory RegistroSueno.fromMap(Map<dynamic, dynamic> map) => RegistroSueno(
    id: map['id'] as String,
    inicio: DateTime.parse(map['inicio'] as String),
    fin: DateTime.parse(map['fin'] as String),
    calidad: (map['calidad'] as num).toInt(),
    origen: OrigenRegistro.values.firstWhere(
      (valor) => valor.name == map['origen'],
      orElse: () => OrigenRegistro.manual,
    ),
    notas: map['notas'] as String? ?? '',
    etiquetas: (map['etiquetas'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .map(EtiquetaSueno.desdeNombre)
        .whereType<EtiquetaSueno>()
        .toList(),
    remoteId: map['remoteId'] as String?,
    synced: map['synced'] as bool? ?? false,
    ownerId: map['ownerId'] as String?,
    updatedAt: map['updatedAt'] is String
        ? DateTime.tryParse(map['updatedAt'] as String)
        : null,
    avgHeartRate: (map['avgHeartRate'] as num?)?.toInt(),
  );
}
