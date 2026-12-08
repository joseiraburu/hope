// Estado emocional (0.6): modelo, guardado, sentimientos añadidos, copia de
// seguridad, combinación, gráfica, pantalla, historial y pantalla completa
// de los gráficos.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hope/app.dart';
import 'package:hope/charts/aggregation.dart';
import 'package:hope/charts/emotion_stats.dart';
import 'package:hope/data/backup.dart';
import 'package:hope/data/merge.dart';
import 'package:hope/data/stores.dart';
import 'package:hope/export/backup_flow.dart';
import 'package:hope/l10n/strings.dart';
import 'package:hope/models/emotion.dart';
import 'package:hope/models/pain_record.dart';
import 'package:hope/screens/charts_screen.dart';
import 'package:hope/screens/emotion_screen.dart';
import 'package:hope/screens/history_screen.dart';
import 'package:hope/state/app_controller.dart';

import 'helpers.dart';

Future<void> setScreen(WidgetTester tester, Size logical) async {
  tester.view.devicePixelRatio = 2.0;
  tester.view.physicalSize = logical * 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

PainRecord pain(DateTime at, int intensity) => PainRecord(
      id: newUuid(),
      dateTime: at,
      sex: 'female',
      painIntensity: intensity,
      zones: const ['pies_izq', 'pies_der'],
      zoneCount: 1,
      surfacePct: 7,
      eventIntensity: 2,
      eventTypes: const ['quemazon'],
      eventFrequency: 60,
      seed: 3,
    );

DateTime daysAgo(int n, [int hour = 10]) {
  final t = DateTime.now();
  return DateTime(t.year, t.month, t.day - n, hour);
}

/// Varios días con registros emocionales (y un sentimiento propio).
EmotionData sampleEmotions() => EmotionData(
      defs: const [EmotionDef(id: 'sen_ansiedad', name: 'Ansiedad')],
      entries: [
        for (var ago = 9; ago >= 1; ago--)
          EmotionEntry(
            id: 'e$ago',
            dateTime: daysAgo(ago, 9 + ago % 3),
            ratings: [
              EmotionRating(id: 'estres', value: 1 + ago % 5),
              if (ago % 2 == 0) EmotionRating(id: 'pena', value: 2),
              if (ago % 3 == 0) EmotionRating(id: 'sen_ansiedad', value: 4, name: 'Ansiedad'),
            ],
          ),
      ],
    );

void main() {
  group('modelo', () {
    test('un registro se guarda y se lee igual; cada estado una vez', () {
      final e = EmotionEntry(
        id: 'e1',
        dateTime: DateTime(2026, 12, 8, 9, 30),
        ratings: [
          EmotionRating(id: 'estres', value: 4),
          EmotionRating(id: 'sen_abc', value: 2, name: 'Ansiedad'),
          EmotionRating(id: 'estres', value: 1),
        ],
        note: 'Discusión',
      );
      expect(e.ratings.length, 2);
      final back = EmotionEntry.fromJson(jsonDecode(jsonEncode(e.toJson())) as Map<String, dynamic>);
      expect(back.id, 'e1');
      expect(back.dateTime, e.dateTime);
      expect(back.valueOf('estres'), 4);
      expect(back.valueOf('pena'), isNull);
      expect(back.ratings[1].name, 'Ansiedad');
      expect(back.note, 'Discusión');
      expect(back.maxValue, 4);
      expect(EmotionRating(id: 'pena', value: 9).value, emotionLevelMax);
      expect(EmotionRating(id: 'pena', value: 0).value, emotionLevelMin);
    });

    test('nombres y escala en los dos idiomas', () {
      const es = S('es');
      const en = S('en');
      expect([for (final id in builtInEmotionIds) es.emotionName(id)],
          ['Estrés', 'Disgusto', 'Pena', 'Rabia', 'Cansancio', 'Rencor']);
      expect(en.emotionName('rencor'), 'Resentment');
      expect(es.emotionLevelValue(4), '4 · Bastante');
      expect(es.emotionRatingName('sen_x', 'Miedo'), 'Miedo');
      expect(en.emotionRatingName('pena', null), 'Sadness');
      expect(es.emotionScaleText, startsWith('1 = muy poco'));
    });
  });

  group('estado', () {
    test('guardar varios estados a la vez, borrar y deshacer', () async {
      final c = await testController();
      final e = EmotionEntry.create(
        dateTime: DateTime.now(),
        ratings: [EmotionRating(id: 'estres', value: 3), EmotionRating(id: 'pena', value: 5)],
        note: '  Mal día ',
      );
      await c.saveEmotion(e);
      expect(c.emotionEntries.length, 1);
      expect(c.emotionsOn(DateTime.now()).length, 1);
      expect(c.emotionEntries.single.note, 'Mal día');
      expect(c.emotionSummary(c.emotionEntries.single), 'Estrés 3 · Pena 5');

      final removed = await c.deleteEmotion(e.id);
      expect(c.emotionEntries, isEmpty);
      await c.restoreEmotion(removed!);
      expect(c.emotionEntries.single.id, e.id);

      await c.deleteAll();
      expect(c.emotionEntries, isEmpty);
    });

    test('añadir sentimientos sin duplicar y quitarlos de la lista', () async {
      final c = await testController();
      final a = await c.addEmotion('  Ansiedad ');
      expect(a.existed, isFalse);
      expect(c.visibleEmotionIds.last, a.id);
      expect(c.emotionName(a.id), 'Ansiedad');
      expect((await c.addEmotion('ansiedad')).existed, isTrue);
      // Los predefinidos se reconocen sin tildes y en inglés.
      expect((await c.addEmotion('ESTRES')).id, 'estres');
      expect((await c.addEmotion('Stress')).id, 'estres');
      expect(c.emotionDefs.length, 1);

      // Sin usar: se borra.
      expect(await c.removeEmotion(a.id), isTrue);
      expect(c.emotionDefs, isEmpty);

      // Usado: solo se oculta y el registro conserva el nombre.
      final b = await c.addEmotion('Miedo');
      await c.saveEmotion(EmotionEntry.create(
        dateTime: DateTime.now(),
        ratings: [EmotionRating(id: b.id, value: 4)],
      ));
      expect(c.emotionEntries.single.ratings.single.name, 'Miedo');
      expect(await c.removeEmotion(b.id), isFalse);
      expect(c.visibleEmotionIds, isNot(contains(b.id)));
      expect(c.emotionSummary(c.emotionEntries.single), 'Miedo 4');

      // Volver a añadirlo lo muestra otra vez.
      expect((await c.addEmotion('miedo')).existed, isTrue);
      expect(c.visibleEmotionIds, contains(b.id));

      // Los predefinidos no se quitan.
      expect(await c.removeEmotion('pena'), isFalse);
      expect(c.visibleEmotionIds, contains('pena'));
    });
  });

  group('copia de seguridad', () {
    test('incluye el estado emocional y los sentimientos añadidos', () async {
      final c = await testController(emotions: sampleEmotions());
      final text = encodeBackup(currentData(c));
      final json = jsonDecode(text) as Map<String, dynamic>;
      expect(json['version'], backupFormatVersion);
      expect((json['estado_emocional'] as List).length, 9);
      expect((json['sentimientos'] as List).length, 1);
      final back = decodeBackup(text)!;
      expect(back.emotions!.length, 9);
      expect(back.emotionDefs!.single.name, 'Ansiedad');

      final target = await testController();
      await target.replaceAll(
        records: back.records,
        treatments: back.treatments,
        medications: back.medications,
        emotionDefs: back.emotionDefs,
        emotions: back.emotions,
      );
      expect(target.emotionEntries.length, 9);
      expect(target.emotionName('sen_ansiedad'), 'Ansiedad');
    });

    test('una copia anterior a la 0.6 conserva el estado emocional del dispositivo', () async {
      const old = '{"formato": "hope-copia", "version": 5, "registros": [], '
          '"medicamentos": [], "tratamientos": [], "deposiciones": []}';
      final data = decodeBackup(old)!;
      expect(data.emotions, isNull);
      final c = await testController(emotions: sampleEmotions());
      await c.replaceAll(
        records: data.records,
        treatments: data.treatments,
        medications: data.medications,
        bowel: data.bowel,
        emotionDefs: data.emotionDefs,
        emotions: data.emotions,
      );
      expect(c.emotionEntries.length, 9);
    });

    test('combinar añade lo nuevo sin duplicar y queda la versión más reciente', () async {
      final when = DateTime(2026, 12, 1, 9);
      final mine = BackupData(
        records: const [],
        treatments: const [],
        medications: const [],
        emotions: [
          EmotionEntry(
            id: 'a',
            dateTime: when,
            ratings: [EmotionRating(id: 'estres', value: 2)],
            updatedAt: DateTime(2026, 12, 1, 10),
          ),
        ],
      );
      final file = BackupData(
        records: const [],
        treatments: const [],
        medications: const [],
        emotionDefs: const [EmotionDef(id: 'sen_x', name: 'Miedo')],
        emotions: [
          EmotionEntry(
            id: 'a',
            dateTime: when,
            ratings: [EmotionRating(id: 'estres', value: 5)],
            updatedAt: DateTime(2026, 12, 2, 10),
          ),
          EmotionEntry(id: 'b', dateTime: when, ratings: [EmotionRating(id: 'sen_x', value: 3, name: 'Miedo')]),
        ],
      );
      final merged = mergeBackup(mine, file);
      expect(merged.added.emotion, 1);
      expect(merged.updated, 1);
      expect(merged.data.emotions!.length, 2);
      expect(merged.data.emotions!.firstWhere((e) => e.id == 'a').valueOf('estres'), 5);
      expect(merged.data.emotionDefs!.single.id, 'sen_x');
      expect(const S('es').dataCounts(merged.added), endsWith('Emocional: 1 registro'));
    });

    test('el informe completo en HTML lleva el estado emocional', () async {
      final c = await testController(emotions: sampleEmotions());
      final html = buildFullExport(c);
      expect(html, contains('id="emocional"'));
      expect(html, contains('Ansiedad'));
      expect(decodeExportFile(html)!.emotions!.length, 9);
      saveSample('informe_completo_emocional.html', utf8.encode(html));
    });
  });

  test('estadística por día de la gráfica', () {
    final days = emotionDays(
      [
        EmotionEntry(id: 'a', dateTime: DateTime(2026, 12, 2, 20), ratings: [EmotionRating(id: 'estres', value: 4)]),
        EmotionEntry(
          id: 'b',
          dateTime: DateTime(2026, 12, 2, 8),
          ratings: [EmotionRating(id: 'estres', value: 2), EmotionRating(id: 'sen_x', value: 5, name: 'Miedo')],
        ),
        EmotionEntry(id: 'c', dateTime: DateTime(2026, 12, 4, 9), ratings: [EmotionRating(id: 'pena', value: 3)]),
      ],
      DateTime(2026, 12, 1),
      DateTime(2026, 12, 4, 18),
    );
    expect(days.length, 4);
    expect(days.map((d) => d.count), [0, 2, 0, 1]);
    expect(days[1].means['estres'], 3);
    expect(days[1].entries.first.id, 'b'); // Del más temprano al más tardío.
    expect(days[0].means, isEmpty);
    expect(emotionIdsIn(days, builtInEmotionIds), ['estres', 'pena', 'sen_x']);
    expect(storedEmotionName(days, 'sen_x'), 'Miedo');
  });

  group('pantalla', () {
    testWidgets('se abre desde el inicio, se puntúan varios estados, se añade otro y se guarda',
        (tester) async {
      await setScreen(tester, const Size(412, 915));
      final c = await testController();
      await tester.pumpWidget(HopeApp(controller: c));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byKey(const ValueKey('tile-emotion')));
      await settle(tester);
      expect(find.byType(EmotionScreen), findsOneWidget);
      for (final name in const ['Estrés', 'Disgusto', 'Pena', 'Rabia', 'Cansancio', 'Rencor']) {
        expect(find.text(name), findsOneWidget, reason: name);
      }

      // Sin puntuar nada no se puede guardar. (El botón está más abajo,
      // fuera de la pantalla.)
      final save = find.byKey(const ValueKey('emotion-save'), skipOffstage: false);
      expect(tester.widget<FilledButton>(save).onPressed, isNull);

      // Varios a la vez; tocar otra vez el mismo número lo quita.
      await tester.tap(find.byKey(const ValueKey('emotion-estres-4')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('emotion-pena-2')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const ValueKey('emotion-rencor-5'), skipOffstage: false));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('emotion-rencor-5')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('emotion-rencor-5')));
      await tester.pump();
      // (Las filas de arriba han quedado fuera de la pantalla al desplazarse.)
      expect(find.text('4 · Bastante', skipOffstage: false), findsOneWidget);
      expect(find.text('2 · Poco', skipOffstage: false), findsOneWidget);
      expect(find.text('5 · Mucho', skipOffstage: false), findsNothing);

      // Otro sentimiento.
      await tester.ensureVisible(find.byKey(const ValueKey('emotion-add'), skipOffstage: false));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('emotion-add')));
      await settle(tester);
      await tester.enterText(find.byType(TextField).last, 'Ansiedad');
      await tester.tap(find.text('Aceptar'));
      await settle(tester);
      final id = c.findEmotionByName('Ansiedad')!;
      await tester.ensureVisible(find.byKey(ValueKey('emotion-$id-3'), skipOffstage: false));
      await tester.pump();
      await tester.tap(find.byKey(ValueKey('emotion-$id-3')));
      await tester.pump();

      await tester.ensureVisible(save);
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('emotion-save')));
      // El aviso sustituye al anterior: primero sale uno y luego entra el otro.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }

      final entry = c.emotionEntries.single;
      expect(entry.valueOf('estres'), 4);
      expect(entry.valueOf('pena'), 2);
      expect(entry.valueOf('rencor'), isNull);
      expect(entry.valueOf(id), 3);
      expect(c.emotionSummary(entry), 'Estrés 4 · Pena 2 · Ansiedad 3');
      expect(find.text('Estado emocional guardado'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('el historial tiene la pestaña Emocional', (tester) async {
      await setScreen(tester, const Size(412, 915));
      final c = await testController(emotions: sampleEmotions());
      await tester.pumpWidget(HopeApp(controller: c));
      await tester.pump(const Duration(milliseconds: 300));
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.push(MaterialPageRoute<void>(builder: (_) => const HistoryScreen(initialTab: HistoryTab.emotion)));
      await settle(tester);
      expect(find.textContaining('Estrés'), findsWidgets);
      expect(find.textContaining('Ansiedad'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  });

  group('gráficos a pantalla completa', () {
    Future<AppController> chartsController() async {
      final c = await testController(
        records: [for (var ago = 20; ago >= 0; ago--) pain(daysAgo(ago), 3 + ago % 5)],
        emotions: sampleEmotions(),
      );
      return c;
    }

    Future<void> openCharts(WidgetTester tester, AppController c, {int tab = 0}) async {
      // Una app nueva cada vez (sin pantallas de antes debajo).
      await tester.pumpWidget(HopeApp(key: UniqueKey(), controller: c));
      await tester.pump(const Duration(milliseconds: 300));
      final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
      nav.push(MaterialPageRoute<void>(builder: (_) => ChartsScreen(initialTab: tab)));
      await settle(tester);
    }

    testWidgets('dolor: entra, mantiene la agrupación y la vista, y sale con el botón o con Atrás',
        (tester) async {
      await setScreen(tester, const Size(412, 915));
      final c = await chartsController();
      await openCharts(tester, c);
      await tester.tap(find.text('Semana'));
      await settle(tester);

      await tester.tap(find.byKey(const ValueKey('charts-fullscreen')));
      await settle(tester);
      expect(find.byType(TabBar), findsNothing);
      expect(find.byKey(const ValueKey('charts-exit-fullscreen')), findsOneWidget);
      expect(find.text('Evolución del dolor'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('charts-exit-fullscreen')));
      await settle(tester);
      expect(find.byType(TabBar), findsOneWidget);
      final grouping = tester.widget<SegmentedButton<Grouping>>(find.byType(SegmentedButton<Grouping>));
      expect(grouping.selected, {Grouping.week});

      // «Atrás» en pantalla completa vuelve a los gráficos, no al inicio.
      await tester.tap(find.byKey(const ValueKey('charts-fullscreen')));
      await settle(tester);
      await tester.state<NavigatorState>(find.byType(Navigator).first).maybePop();
      await settle(tester);
      expect(find.byType(ChartsScreen), findsOneWidget);
      expect(find.byType(TabBar), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('deposiciones y emocional conservan el periodo, la vista y los estados ocultos',
        (tester) async {
      await setScreen(tester, const Size(412, 915));
      final c = await chartsController();

      // Deposiciones: 7 días en tabla.
      await openCharts(tester, c, tab: 1);
      await tester.tap(find.text('7 días'));
      await tester.pump();
      await tester.tap(find.text('Tabla'));
      await settle(tester);
      await tester.tap(find.byKey(const ValueKey('charts-fullscreen')));
      await settle(tester);
      expect(find.text('Gráfica de deposiciones'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('charts-exit-fullscreen')));
      await settle(tester);
      expect(tester.widget<SegmentedButton<int>>(find.byType(SegmentedButton<int>)).selected, {7});
      expect(tester.widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>)).selected, {true});

      // Emocional: se oculta «Pena» y se mantiene oculta a pantalla completa.
      await tester.tap(find.byKey(const ValueKey('charts-tab-emotion')));
      await settle(tester);
      expect(find.byKey(const ValueKey('emotion-chip-estres')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('emotion-chip-pena')));
      await tester.pump();
      bool chipSelected(String id) =>
          tester.widget<FilterChip>(find.byKey(ValueKey('emotion-chip-$id'))).selected;
      expect(chipSelected('pena'), isFalse);
      await tester.tap(find.byKey(const ValueKey('charts-fullscreen')));
      await settle(tester);
      expect(find.text('Gráfica del estado emocional'), findsOneWidget);
      expect(chipSelected('pena'), isFalse);
      expect(chipSelected('estres'), isTrue);
      await tester.tap(find.byKey(const ValueKey('charts-exit-fullscreen')));
      await settle(tester);
      expect(chipSelected('pena'), isFalse);
      expect(tester.takeException(), isNull);
    });

    for (final size in const [Size(852, 393), Size(740, 360), Size(1280, 800)]) {
      testWidgets('a pantalla completa en horizontal cabe sin desbordarse (${size.width}×${size.height})',
          (tester) async {
        await setScreen(tester, size);
        final c = await chartsController();
        for (final tab in const [0, 1, 2]) {
          await openCharts(tester, c, tab: tab);
          await tester.tap(find.byKey(const ValueKey('charts-fullscreen')));
          await settle(tester);
          expect(tester.takeException(), isNull, reason: 'pestaña $tab');
        }
      });
    }
  });
}
