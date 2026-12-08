// HOPE – registro visual del dolor neuropático crónico.
// Copyright (C) 2026 joseiraburu y colaboradores. Licencia GPL-3.0-or-later.

import 'package:flutter/services.dart';

/// Gira la pantalla a horizontal y oculta las barras del sistema
/// ([on] = true), o devuelve la app a su estado normal: cualquier
/// orientación y las barras visibles.
///
/// En el escritorio no hay nada que girar, y en las pruebas no hay sistema
/// al que pedírselo: los errores se ignoran.
Future<void> setLandscapeFullscreen(bool on) async {
  try {
    if (on) {
      await SystemChrome.setPreferredOrientations(const [
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      await SystemChrome.setPreferredOrientations(const []);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: SystemUiOverlay.values);
    }
  } catch (_) {
    // Plataforma sin orientación ni barras del sistema: nada que hacer.
  }
}
