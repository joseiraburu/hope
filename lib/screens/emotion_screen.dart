// HOPE – registro visual del dolor neuropático crónico.
// Copyright (C) 2026 joseiraburu y colaboradores. Licencia GPL-3.0-or-later.

import 'package:flutter/material.dart';

import '../models/emotion.dart';
import '../models/food.dart' show dayOf;
import '../state/app_controller.dart';
import '../utils/format.dart';
import '../widgets/dialogs.dart';
import '../widgets/emotion_style.dart';
import '../widgets/home_action.dart';
import 'bowel_screen.dart' show bowelDayLabel;

/// Días que muestra la lista de la propia sección (el resto está en
/// Historial → Emocional).
const int emotionRecentDays = 30;

/// Estado emocional: cada registro con su fecha y hora y la intensidad, de
/// 1 (muy poco) a 5 (mucho), de cada estado que se sienta (estrés, disgusto,
/// pena, rabia, cansancio, rencor y los sentimientos que añada el usuario).
/// No son excluyentes: se pueden puntuar varios a la vez.
class EmotionScreen extends StatefulWidget {
  const EmotionScreen({super.key, this.editing});

  /// Registro que se abre para editarlo (desde el Historial). Al guardar, la
  /// pantalla se cierra.
  final EmotionEntry? editing;

  @override
  State<EmotionScreen> createState() => _EmotionScreenState();
}

class _EmotionScreenState extends State<EmotionScreen> {
  final TextEditingController _note = TextEditingController();

  /// Registro que se está editando (null = uno nuevo).
  EmotionEntry? _editing;

  /// Fecha y hora elegidas. Mientras no se toquen, se guarda la hora actual.
  DateTime _when = DateTime.now();
  bool _whenChosen = false;

  /// Puntuación de cada estado (solo los puntuados).
  final Map<String, int> _values = {};

  /// Nombres guardados en el registro que se edita, por si alguno de sus
  /// sentimientos ya no está en la lista.
  final Map<String, String> _names = {};
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    final editing = widget.editing;
    if (editing != null) _apply(editing);
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _apply(EmotionEntry? entry) {
    final ratings = entry?.ratings ?? const <EmotionRating>[];
    _editing = entry;
    _when = entry?.dateTime ?? DateTime.now();
    _whenChosen = entry != null;
    _values
      ..clear()
      ..addAll({for (final r in ratings) r.id: r.value});
    _names
      ..clear()
      ..addAll({
        for (final r in ratings)
          if (r.name != null) r.id: r.name!,
      });
    _note.text = entry?.note ?? '';
    _dirty = false;
  }

  /// Estados que se muestran: los de la lista y, al editar, los del registro
  /// que ya no estén en ella.
  List<String> _shownIds(AppController app) {
    final ids = [...app.visibleEmotionIds];
    for (final id in _values.keys) {
      if (!ids.contains(id)) ids.add(id);
    }
    return ids;
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final s = AppScope.read(context).strings;
    return confirmAction(context, title: s.foodUnsaved, confirmLabel: s.discard);
  }

  Future<void> _edit(EmotionEntry entry) async {
    if (_editing?.id == entry.id) return;
    if (!await _confirmDiscard() || !mounted) return;
    setState(() => _apply(entry));
  }

  Future<void> _startNew() async {
    if (!await _confirmDiscard() || !mounted) return;
    setState(() => _apply(null));
  }

  Future<void> _pickWhen() async {
    final initial = _whenChosen ? _when : DateTime.now();
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(now) ? now : initial,
      firstDate: DateTime(2000),
      lastDate: now,
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(initial));
    if (!mounted) return;
    setState(() {
      _when = DateTime(d.year, d.month, d.day, t?.hour ?? initial.hour, t?.minute ?? initial.minute);
      _whenChosen = true;
      _dirty = true;
    });
  }

  /// Toca un número: lo marca; si ya estaba marcado, lo quita.
  void _setValue(String id, int value) {
    setState(() {
      if (_values[id] == value) {
        _values.remove(id);
      } else {
        _values[id] = value;
      }
      _dirty = true;
    });
  }

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _addOther() async {
    final app = AppScope.read(context);
    final s = app.strings;
    final name = await askText(
      context,
      title: s.emotionAddTitle,
      label: s.emotionNameLabel,
      hint: s.emotionAddHint,
      maxLength: emotionNameMaxLength,
    );
    if (name == null || cleanEmotionName(name).isEmpty || !mounted) return;
    final result = await app.addEmotion(name);
    if (!mounted) return;
    final shown = app.emotionName(result.id);
    _snack(result.existed ? s.emotionExists(shown) : s.emotionAdded(shown));
  }

  Future<void> _remove(String id) async {
    final app = AppScope.read(context);
    final s = app.strings;
    final name = app.emotionName(id, fallback: _names[id]);
    final ok = await confirmAction(
      context,
      title: s.emotionRemoveQuestion(name),
      message: s.emotionRemoveHelp,
      confirmLabel: s.emotionRemove,
    );
    if (!ok || !mounted) return;
    await app.removeEmotion(id);
    if (!mounted) return;
    setState(() {
      if (_values.remove(id) != null) _dirty = true;
    });
    _snack(s.emotionRemoved(name));
  }

  Future<void> _save() async {
    if (_values.isEmpty) return;
    final app = AppScope.read(context);
    final s = app.strings;
    final when = _whenChosen ? _when : DateTime.now();
    final ratings = <EmotionRating>[
      for (final id in _shownIds(app))
        if (_values[id] != null)
          EmotionRating(
            id: id,
            value: _values[id]!,
            name: isBuiltInEmotion(id) ? null : app.emotionName(id, fallback: _names[id]),
          ),
    ];
    final editing = _editing;
    final entry = editing == null
        ? EmotionEntry.create(dateTime: when, ratings: ratings, note: _note.text)
        : editing.copyWith(dateTime: when, ratings: ratings, note: _note.text);
    await app.saveEmotion(entry);
    if (!mounted) return;
    setState(() => _apply(null));
    _snack(editing == null ? s.emotionSaved : s.emotionUpdated);
    // Abierta desde el Historial para editar un registro: se vuelve allí.
    if (widget.editing != null) Navigator.of(context).pop();
  }

  Future<void> _delete(EmotionEntry entry) async {
    final app = AppScope.read(context);
    final s = app.strings;
    final ok = await confirmAction(
      context,
      title: s.deleteEmotionQuestion,
      message: '${formatDateTime(entry.dateTime, app.language)} · ${app.emotionSummary(entry)}',
      confirmLabel: s.delete,
    );
    if (!ok || !mounted) return;
    final removed = await app.deleteEmotion(entry.id);
    if (removed == null || !mounted) return;
    if (_editing?.id == removed.id) setState(() => _apply(null));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(s.emotionDeleted),
        action: SnackBarAction(label: s.undo, onPressed: () => app.restoreEmotion(removed)),
      ));
  }

  Future<void> _onBlockedPop(bool didPop) async {
    if (didPop) return;
    if (!await _confirmDiscard() || !mounted) return;
    setState(() => _dirty = false);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final s = app.strings;
    final lang = app.language;
    final theme = Theme.of(context);
    final editing = _editing;
    final ids = _shownIds(app);

    // Registros de los últimos días, agrupados por día.
    final today = dayOf(DateTime.now());
    final since = DateTime(today.year, today.month, today.day - (emotionRecentDays - 1));
    final recent = [for (final e in app.emotionEntries) if (!e.dateTime.isBefore(since)) e];
    final older = app.emotionEntries.length - recent.length;
    final byDay = <String, List<EmotionEntry>>{};
    for (final e in recent) {
      byDay.putIfAbsent(e.dayKeyText, () => []).add(e);
    }

    return PopScope<Object?>(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) => _onBlockedPop(didPop),
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.emotion),
          actions: const [HomeAction()],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                if (editing != null)
                  Card(
                    color: theme.colorScheme.secondaryContainer,
                    margin: const EdgeInsets.only(bottom: 12),
                    child: ListTile(
                      leading: const Icon(Icons.edit_outlined),
                      title: Text(s.emotionEditing(formatDateTime(editing.dateTime, lang))),
                      trailing: TextButton(onPressed: _startNew, child: Text(s.emotionNew)),
                    ),
                  ),
                Text(s.bowelWhen, style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ActionChip(
                    key: const ValueKey('emotion-when'),
                    avatar: const Icon(Icons.schedule, size: 18),
                    label: Text(_whenChosen
                        ? formatDateTime(_when, lang)
                        : '${s.now} · ${formatTime(DateTime.now())}'),
                    tooltip: s.changeDate,
                    onPressed: _pickWhen,
                  ),
                ),
                const SizedBox(height: 20),
                Text(s.emotionHowFeel, style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(s.emotionScaleHelp, style: theme.textTheme.bodySmall),
                const SizedBox(height: 10),
                for (final id in ids)
                  _EmotionRow(
                    key: ValueKey('emotion-row-$id'),
                    id: id,
                    name: app.emotionName(id, fallback: _names[id]),
                    value: _values[id],
                    onChanged: (v) => _setValue(id, v),
                    onRemove: isBuiltInEmotion(id) ? null : () => _remove(id),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const ValueKey('emotion-add'),
                    onPressed: _addOther,
                    icon: const Icon(Icons.add),
                    label: Text(s.emotionAddOther),
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _note,
                  maxLength: 300,
                  minLines: 1,
                  maxLines: 3,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: s.note,
                    hintText: s.emotionNoteHint,
                    border: const OutlineInputBorder(),
                  ),
                  onChanged: (_) {
                    if (!_dirty) setState(() => _dirty = true);
                  },
                ),
                const SizedBox(height: 8),
                FilledButton.icon(
                  key: const ValueKey('emotion-save'),
                  onPressed: _values.isEmpty ? null : _save,
                  icon: const Icon(Icons.check),
                  label: Text(_values.isEmpty ? s.chooseEmotion : s.save),
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                ),
                const SizedBox(height: 32),
                Text(s.recentEmotion(emotionRecentDays), style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                if (app.emotionEntries.isEmpty)
                  Text(s.emotionEmpty, style: theme.textTheme.bodyMedium)
                else if (recent.isEmpty)
                  Text(s.emotionNoneRecent(emotionRecentDays), style: theme.textTheme.bodyMedium),
                for (final group in byDay.entries) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                    child: Text(
                      '${bowelDayLabel(app, group.value.first.day)} · ${s.nRecords(group.value.length)}',
                      style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary),
                    ),
                  ),
                  for (final e in group.value)
                    Card(
                      margin: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        leading: EmotionLevelBadge(value: e.maxValue),
                        title: Text('${formatTime(e.dateTime)} · ${app.emotionSummary(e)}'),
                        subtitle: e.note.isEmpty ? null : Text(e.note),
                        selected: editing?.id == e.id,
                        trailing: IconButton(
                          tooltip: s.delete,
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => _delete(e),
                        ),
                        onTap: () => _edit(e),
                      ),
                    ),
                ],
                if (older > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(s.emotionOlderInHistory, style: theme.textTheme.bodySmall),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Un estado con sus cinco números (1 a 5). Tocar el número marcado lo
/// quita.
class _EmotionRow extends StatelessWidget {
  const _EmotionRow({
    super.key,
    required this.id,
    required this.name,
    required this.value,
    required this.onChanged,
    this.onRemove,
  });

  final String id;
  final String name;
  final int? value;
  final ValueChanged<int> onChanged;

  /// Solo en los sentimientos añadidos por el usuario.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context).strings;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final v = value;
    final accent = v == null ? scheme.outlineVariant : emotionLevelColor(v);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: v == null ? scheme.surfaceContainerLow : emotionLevelColor(v).withValues(alpha: 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: accent, width: v == null ? 1 : 1.5),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(12, onRemove == null ? 10 : 2, onRemove == null ? 12 : 2, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  v == null ? s.emotionNotRated : s.emotionLevelValue(v),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: v == null ? scheme.onSurfaceVariant : scheme.onSurface,
                    fontWeight: v == null ? FontWeight.w400 : FontWeight.w700,
                  ),
                ),
                if (onRemove != null)
                  IconButton(
                    tooltip: s.emotionRemove,
                    icon: const Icon(Icons.close, size: 20),
                    visualDensity: VisualDensity.compact,
                    onPressed: onRemove,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Padding(
              padding: EdgeInsets.only(right: onRemove == null ? 0 : 10),
              child: Row(
                children: [
                  for (var n = emotionLevelMin; n <= emotionLevelMax; n++) ...[
                    if (n > emotionLevelMin) const SizedBox(width: 6),
                    Expanded(
                      child: _LevelButton(
                        key: ValueKey('emotion-$id-$n'),
                        value: n,
                        selected: v == n,
                        semantics: s.emotionRateSemantics(name, n),
                        onTap: () => onChanged(n),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Un número de la escala, grande para tocarlo con facilidad.
class _LevelButton extends StatelessWidget {
  const _LevelButton({
    super.key,
    required this.value,
    required this.selected,
    required this.semantics,
    required this.onTap,
  });

  final int value;
  final bool selected;
  final String semantics;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = emotionLevelColor(value);
    return Semantics(
      button: true,
      selected: selected,
      label: semantics,
      excludeSemantics: true,
      child: Material(
        color: selected ? color : scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: selected ? color : scheme.outlineVariant),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(
            height: 46,
            child: Center(
              child: Text(
                '$value',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : scheme.onSurface,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
