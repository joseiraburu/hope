// HOPE – registro visual del dolor neuropático crónico.
// Copyright (C) 2026 joseiraburu y colaboradores. Licencia GPL-3.0-or-later.

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../charts/emotion_stats.dart';
import '../l10n/strings.dart';
import '../models/food.dart' show dayOf;
import '../state/app_controller.dart';
import '../utils/format.dart';
import 'emotion_style.dart';

/// Periodos que se pueden elegir en la gráfica emocional, en días.
const List<int> emotionChartPeriods = [7, 14, 30, 90];

/// Gráfica del estado emocional: la media de cada día de cada estado
/// puntuado (de 1 a 5), una línea por estado, o la misma información en una
/// tabla. Los estados se muestran u ocultan tocando su nombre.
class EmotionChartView extends StatefulWidget {
  const EmotionChartView({super.key, this.now, this.fullscreen = false});

  /// «Hoy» (para las pruebas).
  final DateTime? now;

  /// A pantalla completa: sin los controles de periodo y vista (se
  /// conservan los elegidos).
  final bool fullscreen;

  @override
  State<EmotionChartView> createState() => _EmotionChartViewState();
}

class _EmotionChartViewState extends State<EmotionChartView> {
  int _days = 30;
  bool _table = false;

  /// Estados ocultos en la gráfica.
  final Set<String> _hidden = {};

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.strings;
    final lang = app.language;
    final theme = Theme.of(context);
    final today = dayOf(widget.now ?? DateTime.now());
    final from = DateTime(today.year, today.month, today.day - (_days - 1));
    final days = emotionDays(app.emotionEntries, from, today);
    final ids = emotionIdsIn(days, app.visibleEmotionIds);
    final total = days.fold<int>(0, (a, d) => a + d.count);
    final daysWith = days.where((d) => d.count > 0).length;
    String nameOf(String id) => app.emotionName(id, fallback: storedEmotionName(days, id));
    final shown = [for (final id in ids) if (!_hidden.contains(id)) id];

    final controls = Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SegmentedButton<int>(
            segments: [
              for (final d in emotionChartPeriods) ButtonSegment<int>(value: d, label: Text(s.days(d))),
            ],
            selected: {_days},
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            onSelectionChanged: (v) => setState(() => _days = v.first),
          ),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment<bool>(value: false, label: Text(s.viewChart)),
              ButtonSegment<bool>(value: true, label: Text(s.viewTable)),
            ],
            selected: {_table},
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            onSelectionChanged: (v) => setState(() => _table = v.first),
          ),
        ],
      ),
    );

    final legend = total == 0 || _table
        ? null
        : SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              children: [
                for (final id in ids)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: FilterChip(
                      key: ValueKey('emotion-chip-$id'),
                      avatar: _ColorDot(color: emotionColor(app, id)),
                      label: Text(nameOf(id)),
                      selected: !_hidden.contains(id),
                      showCheckmark: false,
                      visualDensity: VisualDensity.compact,
                      tooltip: s.emotionChartPickHint,
                      onSelected: (_) => setState(() {
                        if (!_hidden.remove(id)) _hidden.add(id);
                      }),
                    ),
                  ),
              ],
            ),
          );

    final summaryText =
        total == 0 ? s.emotionChartEmpty : s.emotionChartSummary(total, daysWith, days.length);

    final Widget body;
    if (total == 0) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(s.emotionChartEmpty, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
        ),
      );
    } else if (_table) {
      body = _EmotionTable(days: days.reversed.where((d) => d.count > 0).toList());
    } else {
      body = Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 12, 4),
        child: Semantics(
          label: s.emotionChartTitle,
          value: summaryText,
          child: CustomPaint(
            size: Size.infinite,
            painter: _EmotionChartPainter(
              days: days,
              ids: shown,
              colors: {for (final id in shown) id: emotionColor(app, id)},
              s: s,
              lang: lang,
              text: theme.colorScheme.onSurface,
              muted: theme.colorScheme.onSurfaceVariant,
              grid: theme.colorScheme.outlineVariant,
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.fullscreen) controls,
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            '${formatDayRange(from, today, lang)} · $summaryText',
            style: theme.textTheme.bodySmall,
          ),
        ),
        if (legend != null) legend,
        Expanded(child: body),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            s.emotionScaleText,
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

/// Muestra del color de un estado en la leyenda.
class _ColorDot extends StatelessWidget {
  const _ColorDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}

/// Dibuja la media de cada día de cada estado: puntos unidos por una línea
/// cuando hay datos en días seguidos (los días sin registros quedan como
/// huecos).
class _EmotionChartPainter extends CustomPainter {
  _EmotionChartPainter({
    required this.days,
    required this.ids,
    required this.colors,
    required this.s,
    required this.lang,
    required this.text,
    required this.muted,
    required this.grid,
  });

  final List<EmotionDay> days;
  final List<String> ids;
  final Map<String, Color> colors;
  final S s;
  final String lang;
  final Color text;
  final Color muted;
  final Color grid;

  static const double _left = 30;
  static const double _bottomLabels = 22;
  static const double _titleH = 20;

  void _label(Canvas canvas, String value, Offset at, Color color,
      {double size = 11, TextAlign align = TextAlign.left, FontWeight weight = FontWeight.w400}) {
    final tp = TextPainter(
      text: TextSpan(
        text: value,
        style: TextStyle(color: color, fontSize: size, fontWeight: weight, fontFamily: 'Roboto'),
      ),
      textDirection: TextDirection.ltr,
      textAlign: align,
    )..layout();
    var dx = at.dx;
    if (align == TextAlign.center) dx -= tp.width / 2;
    if (align == TextAlign.right) dx -= tp.width;
    tp.paint(canvas, Offset(dx, at.dy - tp.height / 2));
    tp.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (days.isEmpty || size.width < 80 || size.height < 80) return;
    final n = days.length;
    final plotW = size.width - _left;
    final step = plotW / n;
    double xOf(int i) => _left + step * (i + 0.5);
    const top = _titleH + 8;
    final bottom = size.height - _bottomLabels;
    final plotH = bottom - top;
    double yOf(double v) => bottom - (v - 1) / 4 * plotH;

    _label(canvas, s.emotionChartAxis, const Offset(_left, _titleH / 2), text, size: 12, weight: FontWeight.w600);

    final gridPaint = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (var v = 1; v <= 5; v++) {
      final y = yOf(v.toDouble());
      canvas.drawLine(Offset(_left, y), Offset(size.width, y), gridPaint);
      _label(canvas, '$v', Offset(_left - 8, y), emotionLevelColor(v), align: TextAlign.right, weight: FontWeight.w700);
    }

    // Una línea por estado. Si varios coinciden el mismo día, sus puntos se
    // separan un poco para que se vean todos.
    final r = math.max(2.5, math.min(5.5, step * 0.25));
    final spread = math.min(r * 1.2, step * 0.6 / math.max(1, ids.length));
    for (var k = 0; k < ids.length; k++) {
      final id = ids[k];
      final color = colors[id] ?? text;
      final dx = (k - (ids.length - 1) / 2) * spread;
      final line = Paint()
        ..color = color
        ..strokeWidth = 2.2
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      final dot = Paint()..color = color;
      Offset? previous;
      for (var i = 0; i < n; i++) {
        final m = days[i].means[id];
        if (m == null) {
          previous = null;
          continue;
        }
        final p = Offset(xOf(i) + dx, yOf(m));
        if (previous != null) canvas.drawLine(previous, p, line);
        canvas.drawCircle(p, r, dot);
        previous = p;
      }
    }

    // Fechas.
    final labelEvery = math.max(1, (n / math.max(1, (plotW / 64).floor())).ceil());
    for (var i = 0; i < n; i += labelEvery) {
      _label(canvas, formatShortDate(days[i].day, lang), Offset(xOf(i), size.height - _bottomLabels / 2), muted,
          align: TextAlign.center, size: 10);
    }
  }

  @override
  bool shouldRepaint(_EmotionChartPainter old) => true;
}

/// La misma información en una tabla (alternativa accesible).
class _EmotionTable extends StatelessWidget {
  const _EmotionTable({required this.days});

  final List<EmotionDay> days;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.strings;
    final lang = app.language;
    return Scrollbar(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(8),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowHeight: 44,
            dataRowMinHeight: 40,
            dataRowMaxHeight: double.infinity,
            columns: [
              DataColumn(label: Text(s.foodDay)),
              DataColumn(label: Text(s.records), numeric: true),
              DataColumn(label: Text(s.emotionStatesColumn)),
            ],
            rows: [
              for (final d in days)
                DataRow(cells: [
                  DataCell(Text(formatDayLong(d.day, lang))),
                  DataCell(Text('${d.count}')),
                  DataCell(Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      d.entries.map((e) => '${formatTime(e.dateTime)} · ${app.emotionSummary(e)}').join('\n'),
                    ),
                  )),
                ]),
            ],
          ),
        ),
      ),
    );
  }
}
