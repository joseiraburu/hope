// HOPE – registro visual del dolor neuropático crónico.
// Copyright (C) 2026 joseiraburu y colaboradores. Licencia GPL-3.0-or-later.

import 'dart:convert';
import 'dart:io';

import '../models/app_settings.dart';
import '../models/bowel.dart';
import '../models/emotion.dart';
import '../models/food.dart';
import '../models/pain_record.dart';
import '../models/sleep.dart';
import '../models/treatment.dart';

/// Almacén del histórico de registros.
abstract class RecordStore {
  Future<List<PainRecord>> load();
  Future<void> saveAll(List<PainRecord> records);
}

/// Almacén de las preferencias.
abstract class SettingsStore {
  Future<AppSettings> load();
  Future<void> save(AppSettings settings);
}

/// Tratamientos y lista de medicamentos del usuario.
class TreatmentData {
  const TreatmentData({this.medications = const [], this.treatments = const []});

  /// Medicamentos añadidos por el usuario y cambios a los predefinidos.
  final List<MedicationDef> medications;
  final List<Treatment> treatments;
}

/// Almacén de los tratamientos.
abstract class TreatmentStore {
  Future<TreatmentData> load();
  Future<void> save(TreatmentData data);
}

/// Alimentos del usuario y lo que se comió cada día.
class FoodData {
  const FoodData({this.foods = const [], this.days = const []});

  /// Alimentos añadidos por el usuario y cambios a los básicos (ocultos).
  final List<FoodDef> foods;
  final List<FoodDay> days;
}

/// Almacén de la alimentación.
abstract class FoodStore {
  Future<FoodData> load();
  Future<void> save(FoodData data);
}

/// Almacén del sueño (una entrada por noche).
abstract class SleepStore {
  Future<List<SleepEntry>> load();
  Future<void> saveAll(List<SleepEntry> entries);
}

/// Almacén de las deposiciones (puede haber varias al día).
abstract class BowelStore {
  Future<List<BowelEntry>> load();
  Future<void> saveAll(List<BowelEntry> entries);
}

/// Sentimientos añadidos por el usuario y registros del estado emocional.
class EmotionData {
  const EmotionData({this.defs = const [], this.entries = const []});

  /// Sentimientos añadidos por el usuario (los predefinidos no se guardan).
  final List<EmotionDef> defs;
  final List<EmotionEntry> entries;
}

/// Almacén del estado emocional (puede haber varios registros al día).
abstract class EmotionStore {
  Future<EmotionData> load();
  Future<void> save(EmotionData data);
}

class MemoryEmotionStore implements EmotionStore {
  MemoryEmotionStore([this._data = const EmotionData()]);
  EmotionData _data;

  @override
  Future<EmotionData> load() async => _data;

  @override
  Future<void> save(EmotionData data) async => _data = data;
}

/// Versiones en memoria (para pruebas).
class MemoryBowelStore implements BowelStore {
  MemoryBowelStore([List<BowelEntry>? initial]) : _entries = [...?initial];
  List<BowelEntry> _entries;

  @override
  Future<List<BowelEntry>> load() async => [..._entries];

  @override
  Future<void> saveAll(List<BowelEntry> entries) async => _entries = [...entries];
}

class MemoryFoodStore implements FoodStore {
  MemoryFoodStore([this._data = const FoodData()]);
  FoodData _data;

  @override
  Future<FoodData> load() async => _data;

  @override
  Future<void> save(FoodData data) async => _data = data;
}

class MemorySleepStore implements SleepStore {
  MemorySleepStore([List<SleepEntry>? initial]) : _entries = [...?initial];
  List<SleepEntry> _entries;

  @override
  Future<List<SleepEntry>> load() async => [..._entries];

  @override
  Future<void> saveAll(List<SleepEntry> entries) async => _entries = [...entries];
}

class MemoryTreatmentStore implements TreatmentStore {
  MemoryTreatmentStore([this._data = const TreatmentData()]);
  TreatmentData _data;

  @override
  Future<TreatmentData> load() async => _data;

  @override
  Future<void> save(TreatmentData data) async => _data = data;
}

class MemoryRecordStore implements RecordStore {
  MemoryRecordStore([List<PainRecord>? initial]) : _records = [...?initial];
  List<PainRecord> _records;

  @override
  Future<List<PainRecord>> load() async => [..._records];

  @override
  Future<void> saveAll(List<PainRecord> records) async => _records = [...records];
}

class MemorySettingsStore implements SettingsStore {
  MemorySettingsStore([this._settings = const AppSettings()]);
  AppSettings _settings;

  @override
  Future<AppSettings> load() async => _settings;

  @override
  Future<void> save(AppSettings settings) async => _settings = settings;
}

/// Escribe un archivo de forma segura: primero en un temporal y luego lo
/// renombra, para no dejar nunca un archivo a medias.
Future<void> writeFileAtomic(File file, String contents) async {
  await file.parent.create(recursive: true);
  final tmp = File('${file.path}.tmp');
  await tmp.writeAsString(contents, flush: true);
  try {
    await tmp.rename(file.path);
  } on FileSystemException {
    if (await file.exists()) await file.delete();
    await tmp.rename(file.path);
  }
}

/// Si un archivo está dañado, lo aparta en lugar de sobrescribirlo.
Future<void> _setAsideCorrupt(File file) async {
  try {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    await file.rename('${file.path}.danado-$stamp');
  } catch (_) {}
}

/// Histórico guardado en un archivo JSON local.
class JsonFileRecordStore implements RecordStore {
  JsonFileRecordStore(this.directory);

  final Directory directory;
  Future<void> _queue = Future<void>.value();

  File get file => File('${directory.path}${Platform.pathSeparator}hope_registros.json');

  @override
  Future<List<PainRecord>> load() async {
    if (!await file.exists()) return [];
    try {
      final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      final list = data['registros'] as List<dynamic>? ?? const [];
      return [
        for (final r in list) PainRecord.fromJson(r as Map<String, dynamic>)
      ];
    } catch (_) {
      await _setAsideCorrupt(file);
      return [];
    }
  }

  @override
  Future<void> saveAll(List<PainRecord> records) {
    final text = const JsonEncoder.withIndent(' ').convert({
      'formato': 'hope-registros',
      'version': 1,
      'registros': [for (final r in records) r.toJson()],
    });
    // Las escrituras se encadenan para que nunca se pisen entre sí. Si una
    // falla, las siguientes se siguen intentando.
    final next = _queue.then((_) => writeFileAtomic(file, text));
    _queue = next.catchError((Object _) {});
    return next;
  }
}

/// Preferencias guardadas en un archivo JSON local.
class JsonFileSettingsStore implements SettingsStore {
  JsonFileSettingsStore(this.directory);

  final Directory directory;

  File get file => File('${directory.path}${Platform.pathSeparator}hope_ajustes.json');

  @override
  Future<AppSettings> load() async {
    if (!await file.exists()) return const AppSettings();
    try {
      return AppSettings.fromJson(
          jsonDecode(await file.readAsString()) as Map<String, dynamic>);
    } catch (_) {
      await _setAsideCorrupt(file);
      return const AppSettings();
    }
  }

  @override
  Future<void> save(AppSettings settings) =>
      writeFileAtomic(file, jsonEncode(settings.toJson()));
}

/// Tratamientos guardados en un archivo JSON local.
class JsonFileTreatmentStore implements TreatmentStore {
  JsonFileTreatmentStore(this.directory);

  final Directory directory;
  Future<void> _queue = Future<void>.value();

  File get file => File('${directory.path}${Platform.pathSeparator}hope_tratamientos.json');

  @override
  Future<TreatmentData> load() async {
    if (!await file.exists()) return const TreatmentData();
    try {
      final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return TreatmentData(
        medications: [
          for (final m in (data['medicamentos'] as List<dynamic>? ?? const []))
            MedicationDef.fromJson(m as Map<String, dynamic>)
        ],
        treatments: [
          for (final t in (data['tratamientos'] as List<dynamic>? ?? const []))
            Treatment.fromJson(t as Map<String, dynamic>)
        ],
      );
    } catch (_) {
      await _setAsideCorrupt(file);
      return const TreatmentData();
    }
  }

  @override
  Future<void> save(TreatmentData data) {
    final text = const JsonEncoder.withIndent(' ').convert({
      'formato': 'hope-tratamientos',
      'version': 1,
      'medicamentos': [for (final m in data.medications) m.toJson()],
      'tratamientos': [for (final t in data.treatments) t.toJson()],
    });
    final next = _queue.then((_) => writeFileAtomic(file, text));
    _queue = next.catchError((Object _) {});
    return next;
  }
}

/// Alimentación guardada en un archivo JSON local, aparte de los registros de
/// dolor: añadir esta función no toca los datos de versiones anteriores.
class JsonFileFoodStore implements FoodStore {
  JsonFileFoodStore(this.directory);

  final Directory directory;
  Future<void> _queue = Future<void>.value();

  File get file => File('${directory.path}${Platform.pathSeparator}hope_alimentacion.json');

  @override
  Future<FoodData> load() async {
    if (!await file.exists()) return const FoodData();
    try {
      final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return FoodData(
        foods: [
          for (final f in (data['alimentos'] as List<dynamic>? ?? const []))
            FoodDef.fromJson(f as Map<String, dynamic>)
        ],
        days: [
          for (final d in (data['dias'] as List<dynamic>? ?? const []))
            FoodDay.fromJson(d as Map<String, dynamic>)
        ],
      );
    } catch (_) {
      await _setAsideCorrupt(file);
      return const FoodData();
    }
  }

  @override
  Future<void> save(FoodData data) {
    final text = const JsonEncoder.withIndent(' ').convert({
      'formato': 'hope-alimentacion',
      'version': 1,
      'alimentos': [for (final f in data.foods) f.toJson()],
      'dias': [for (final d in data.days) d.toJson()],
    });
    final next = _queue.then((_) => writeFileAtomic(file, text));
    _queue = next.catchError((Object _) {});
    return next;
  }
}

/// Sueño guardado en un archivo JSON local, aparte del resto de datos.
class JsonFileSleepStore implements SleepStore {
  JsonFileSleepStore(this.directory);

  final Directory directory;
  Future<void> _queue = Future<void>.value();

  File get file => File('${directory.path}${Platform.pathSeparator}hope_sueno.json');

  @override
  Future<List<SleepEntry>> load() async {
    if (!await file.exists()) return [];
    try {
      final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return [
        for (final n in (data['noches'] as List<dynamic>? ?? const []))
          SleepEntry.fromJson(n as Map<String, dynamic>)
      ];
    } catch (_) {
      await _setAsideCorrupt(file);
      return [];
    }
  }

  @override
  Future<void> saveAll(List<SleepEntry> entries) {
    final text = const JsonEncoder.withIndent(' ').convert({
      'formato': 'hope-sueno',
      'version': 1,
      'noches': [for (final e in entries) e.toJson()],
    });
    final next = _queue.then((_) => writeFileAtomic(file, text));
    _queue = next.catchError((Object _) {});
    return next;
  }
}

/// Deposiciones guardadas en un archivo JSON local, aparte del resto de
/// datos: añadir esta sección no toca los archivos de versiones anteriores.
class JsonFileBowelStore implements BowelStore {
  JsonFileBowelStore(this.directory);

  final Directory directory;
  Future<void> _queue = Future<void>.value();

  File get file => File('${directory.path}${Platform.pathSeparator}hope_deposiciones.json');

  @override
  Future<List<BowelEntry>> load() async {
    if (!await file.exists()) return [];
    try {
      final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return [
        for (final e in (data['deposiciones'] as List<dynamic>? ?? const []))
          BowelEntry.fromJson(e as Map<String, dynamic>)
      ];
    } catch (_) {
      await _setAsideCorrupt(file);
      return [];
    }
  }

  @override
  Future<void> saveAll(List<BowelEntry> entries) {
    final text = const JsonEncoder.withIndent(' ').convert({
      'formato': 'hope-deposiciones',
      'version': 1,
      'deposiciones': [for (final e in entries) e.toJson()],
    });
    final next = _queue.then((_) => writeFileAtomic(file, text));
    _queue = next.catchError((Object _) {});
    return next;
  }
}

/// Estado emocional guardado en un archivo JSON local, aparte del resto de
/// datos: añadir esta sección no toca los archivos de versiones anteriores.
class JsonFileEmotionStore implements EmotionStore {
  JsonFileEmotionStore(this.directory);

  final Directory directory;
  Future<void> _queue = Future<void>.value();

  File get file => File('${directory.path}${Platform.pathSeparator}hope_emocional.json');

  @override
  Future<EmotionData> load() async {
    if (!await file.exists()) return const EmotionData();
    try {
      final data = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return EmotionData(
        defs: [
          for (final d in (data['sentimientos'] as List<dynamic>? ?? const []))
            EmotionDef.fromJson(d as Map<String, dynamic>)
        ],
        entries: [
          for (final e in (data['registros'] as List<dynamic>? ?? const []))
            EmotionEntry.fromJson(e as Map<String, dynamic>)
        ],
      );
    } catch (_) {
      await _setAsideCorrupt(file);
      return const EmotionData();
    }
  }

  @override
  Future<void> save(EmotionData data) {
    final text = const JsonEncoder.withIndent(' ').convert({
      'formato': 'hope-emocional',
      'version': 1,
      'sentimientos': [for (final d in data.defs) d.toJson()],
      'registros': [for (final e in data.entries) e.toJson()],
    });
    final next = _queue.then((_) => writeFileAtomic(file, text));
    _queue = next.catchError((Object _) {});
    return next;
  }
}
