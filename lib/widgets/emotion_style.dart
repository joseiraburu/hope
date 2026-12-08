// HOPE – registro visual del dolor neuropático crónico.
// Copyright (C) 2026 joseiraburu y colaboradores. Licencia GPL-3.0-or-later.

import 'package:flutter/material.dart';

import '../models/emotion.dart';
import '../state/app_controller.dart';

/// Color de cada intensidad (1–5): violetas, de más claro a más intenso. El
/// rojo se reserva para el dolor. El color siempre va con el número.
Color emotionLevelColor(int value) => switch (value) {
      1 => const Color(0xFF9575CD),
      2 => const Color(0xFF7E57C2),
      3 => const Color(0xFF673AB7),
      4 => const Color(0xFF5E35B1),
      _ => const Color(0xFF4527A0),
    };

/// Colores de los estados predefinidos en la gráfica (uno distinto para
/// cada línea).
const Map<String, Color> _builtInColors = {
  'estres': Color(0xFFE65100),
  'disgusto': Color(0xFF2E7D32),
  'pena': Color(0xFF1565C0),
  'rabia': Color(0xFFAD1457),
  'cansancio': Color(0xFF6D4C41),
  'rencor': Color(0xFF5E35B1),
};

/// Colores para los sentimientos añadidos por el usuario, por orden.
const List<Color> _extraColors = [
  Color(0xFF00838F),
  Color(0xFF9E9D24),
  Color(0xFF546E7A),
  Color(0xFFD81B60),
  Color(0xFF3949AB),
  Color(0xFF8D6E63),
  Color(0xFF00897B),
  Color(0xFFF9A825),
];

/// Color de la línea de un estado en la gráfica.
Color emotionColor(AppController app, String id) {
  final builtIn = _builtInColors[id];
  if (builtIn != null) return builtIn;
  final defs = app.emotionDefs;
  var i = defs.indexWhere((d) => d.id == id);
  if (i < 0) i = id.codeUnits.fold<int>(0, (a, c) => a + c);
  return _extraColors[i % _extraColors.length];
}

/// Círculo con un número de intensidad (1–5), en su color.
class EmotionLevelBadge extends StatelessWidget {
  const EmotionLevelBadge({super.key, required this.value, this.size = 40});

  final int value;
  final double size;

  @override
  Widget build(BuildContext context) {
    final v = value.clamp(emotionLevelMin, emotionLevelMax).toInt();
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: emotionLevelColor(v), shape: BoxShape.circle),
        child: Text(
          '$v',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.45),
        ),
      ),
    );
  }
}
