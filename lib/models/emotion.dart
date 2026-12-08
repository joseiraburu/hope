// HOPE – registro visual del dolor neuropático crónico.
// Copyright (C) 2026 joseiraburu y colaboradores. Licencia GPL-3.0-or-later.

import 'food.dart' show dayKey, dayOf;
import 'pain_record.dart' show isoWithOffset, newUuid;

/// Intensidad de un estado emocional: de 1 (muy poco) a 5 (mucho).
const int emotionLevelMin = 1;
const int emotionLevelMax = 5;

/// Estados emocionales predefinidos, en el orden en que se muestran. Los
/// nombres en cada idioma están en `lib/l10n/strings.dart` (`emotionName`).
const List<String> builtInEmotionIds = ['estres', 'disgusto', 'pena', 'rabia', 'cansancio', 'rencor'];

/// ¿Es uno de los estados predefinidos?
bool isBuiltInEmotion(String id) => builtInEmotionIds.contains(id);

/// Longitud máxima del nombre de un sentimiento añadido por el usuario.
const int emotionNameMaxLength = 40;

/// Quita los espacios sobrantes y recorta el nombre.
String cleanEmotionName(String name) {
  final text = name.trim().split(RegExp(r'\s+')).join(' ');
  return text.length <= emotionNameMaxLength ? text : text.substring(0, emotionNameMaxLength).trim();
}

/// Un sentimiento añadido por el usuario. Si ya se ha puntuado alguna vez,
/// al quitarlo de la lista solo se oculta, para conservar el historial.
class EmotionDef {
  const EmotionDef({required this.id, required this.name, this.hidden = false});

  final String id;
  final String name;
  final bool hidden;

  EmotionDef copyWith({String? name, bool? hidden}) =>
      EmotionDef(id: id, name: name ?? this.name, hidden: hidden ?? this.hidden);

  Map<String, dynamic> toJson() => {
        'id': id,
        'nombre': name,
        if (hidden) 'oculto': true,
      };

  factory EmotionDef.fromJson(Map<String, dynamic> j) => EmotionDef(
        id: (j['id'] as String?) ?? 'sen_${newUuid().substring(0, 8)}',
        name: (j['nombre'] as String?) ?? '',
        hidden: (j['oculto'] as bool?) ?? false,
      );
}

/// La puntuación de un estado en un registro.
class EmotionRating {
  EmotionRating({required this.id, required int value, this.name})
      : value = value.clamp(emotionLevelMin, emotionLevelMax).toInt();

  /// Identificador del estado: uno de [builtInEmotionIds] o el de un
  /// sentimiento añadido por el usuario.
  final String id;

  /// 1 (muy poco) a 5 (mucho).
  final int value;

  /// Nombre de un sentimiento añadido por el usuario (null en los
  /// predefinidos). Va con cada registro para que se entienda aunque el
  /// sentimiento se quite de la lista o el registro se lleve a otro
  /// dispositivo.
  final String? name;

  Map<String, dynamic> toJson() => {
        'id': id,
        if (name != null && name!.trim().isNotEmpty) 'nombre': name,
        'valor': value,
      };

  factory EmotionRating.fromJson(Map<String, dynamic> j) => EmotionRating(
        id: (j['id'] as String?) ?? '',
        value: (j['valor'] as num?)?.toInt() ?? 3,
        name: j['nombre'] as String?,
      );
}

/// Un registro del estado emocional: cuándo y cuánto de cada estado (se
/// pueden puntuar varios a la vez), con una nota opcional.
///
/// Puede haber varios el mismo día, así que cada uno tiene su propio
/// identificador, como las deposiciones.
class EmotionEntry {
  EmotionEntry({
    required this.id,
    required this.dateTime,
    required List<EmotionRating> ratings,
    this.note = '',
    this.updatedAt,
  }) : ratings = List.unmodifiable(_unique(ratings));

  /// Un registro nuevo con un identificador nuevo.
  factory EmotionEntry.create({
    required DateTime dateTime,
    required List<EmotionRating> ratings,
    String note = '',
  }) =>
      EmotionEntry(id: newUuid(), dateTime: dateTime, ratings: ratings, note: note);

  final String id;

  /// Fecha y hora (local).
  final DateTime dateTime;

  /// Estados puntuados, en el orden en que se muestran.
  final List<EmotionRating> ratings;
  final String note;

  /// Última vez que se guardó (para combinar datos de dos dispositivos).
  final DateTime? updatedAt;

  /// Un estado solo puede aparecer una vez (queda la primera puntuación).
  static List<EmotionRating> _unique(List<EmotionRating> list) {
    final seen = <String>{};
    return [
      for (final r in list)
        if (r.id.isNotEmpty && seen.add(r.id)) r,
    ];
  }

  /// Día del registro (medianoche local).
  DateTime get day => dayOf(dateTime);

  /// Clave del día: «2026-12-08».
  String get dayKeyText => dayKey(dateTime);

  bool get isEmpty => ratings.isEmpty;

  /// Puntuación de un estado (null si no se puntuó).
  int? valueOf(String emotionId) {
    for (final r in ratings) {
      if (r.id == emotionId) return r.value;
    }
    return null;
  }

  /// La puntuación más alta del registro (0 si no hay ninguna).
  int get maxValue => ratings.fold<int>(0, (m, r) => r.value > m ? r.value : m);

  EmotionEntry copyWith({
    DateTime? dateTime,
    List<EmotionRating>? ratings,
    String? note,
    DateTime? updatedAt,
  }) =>
      EmotionEntry(
        id: id,
        dateTime: dateTime ?? this.dateTime,
        ratings: ratings ?? this.ratings,
        note: note ?? this.note,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'fecha_hora': isoWithOffset(dateTime),
        'valores': [for (final r in ratings) r.toJson()],
        if (note.isNotEmpty) 'nota': note,
        if (updatedAt != null) 'actualizado': isoWithOffset(updatedAt!),
      };

  factory EmotionEntry.fromJson(Map<String, dynamic> j) {
    final updated = j['actualizado'] as String?;
    return EmotionEntry(
      id: (j['id'] as String?) ?? newUuid(),
      dateTime: DateTime.parse(j['fecha_hora'] as String).toLocal(),
      ratings: [
        for (final r in (j['valores'] as List<dynamic>? ?? const []))
          EmotionRating.fromJson(r as Map<String, dynamic>)
      ],
      note: (j['nota'] as String?) ?? '',
      updatedAt: updated == null ? null : DateTime.tryParse(updated)?.toLocal(),
    );
  }
}
