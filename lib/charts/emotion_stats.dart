// HOPE – registro visual del dolor neuropático crónico.
// Copyright (C) 2026 joseiraburu y colaboradores. Licencia GPL-3.0-or-later.

import '../models/emotion.dart';
import '../models/food.dart' show dayKey, dayOf;

/// Los registros emocionales de un día y la media de cada estado.
class EmotionDay {
  EmotionDay(this.day, List<EmotionEntry> entries)
      : entries = List.unmodifiable(entries),
        means = _means(entries);

  /// Medianoche local del día.
  final DateTime day;

  /// Registros del día, del más temprano al más tardío.
  final List<EmotionEntry> entries;

  /// Media del día de cada estado puntuado (los que no se puntuaron no
  /// aparecen).
  final Map<String, double> means;

  int get count => entries.length;

  static Map<String, double> _means(List<EmotionEntry> entries) {
    final sum = <String, int>{};
    final n = <String, int>{};
    for (final e in entries) {
      for (final r in e.ratings) {
        sum[r.id] = (sum[r.id] ?? 0) + r.value;
        n[r.id] = (n[r.id] ?? 0) + 1;
      }
    }
    return {for (final id in sum.keys) id: sum[id]! / n[id]!};
  }
}

/// Un día por cada fecha de [from] a [to] (las dos incluidas), con sus
/// registros. Los días sin registros quedan vacíos (no se rellenan).
List<EmotionDay> emotionDays(List<EmotionEntry> entries, DateTime from, DateTime to) {
  final byKey = <String, List<EmotionEntry>>{};
  for (final e in entries) {
    byKey.putIfAbsent(e.dayKeyText, () => []).add(e);
  }
  final end = dayOf(to);
  final out = <EmotionDay>[];
  for (var d = dayOf(from); !d.isAfter(end); d = DateTime(d.year, d.month, d.day + 1)) {
    final list = [...?byKey[dayKey(d)]]..sort((a, b) => a.dateTime.compareTo(b.dateTime));
    out.add(EmotionDay(d, list));
  }
  return out;
}

/// Estados con alguna puntuación en [days]: primero en el orden de [order]
/// y después los demás, en el orden en que aparecen.
List<String> emotionIdsIn(List<EmotionDay> days, List<String> order) {
  final present = <String>[];
  final seen = <String>{};
  for (final d in days) {
    for (final e in d.entries) {
      for (final r in e.ratings) {
        if (seen.add(r.id)) present.add(r.id);
      }
    }
  }
  return [
    for (final id in order)
      if (seen.contains(id)) id,
    for (final id in present)
      if (!order.contains(id)) id,
  ];
}

/// Nombre guardado en los registros para un estado (el de un sentimiento
/// añadido por el usuario), o null.
String? storedEmotionName(List<EmotionDay> days, String id) {
  for (final d in days) {
    for (final e in d.entries) {
      for (final r in e.ratings) {
        if (r.id == id && r.name != null && r.name!.trim().isNotEmpty) return r.name;
      }
    }
  }
  return null;
}
