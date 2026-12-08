# HOPE 0.6.0: notas de entrega

Cambios pedidos sobre la 0.5.0: cuadro «Emocional» junto a «Sueño» (la mitad del tamaño cada uno), estados de 1 a 5 no excluyentes con la opción de añadir otros sentimientos, y gráficos a pantalla completa en horizontal conservando los filtros.

## Cambios por archivo

### Nuevos
| Archivo | Qué hace |
| --- | --- |
| `lib/models/emotion.dart` | `EmotionEntry` (id, fecha y hora, puntuaciones, nota, fecha de guardado), `EmotionRating` (estado y valor 1–5; los propios llevan su nombre) y `EmotionDef` (sentimiento añadido por el usuario). |
| `lib/screens/emotion_screen.dart` | Sección Emocional: fecha y hora, los seis estados con sus números 1–5 (tocar otra vez quita), «Añadir otro sentimiento», quitar los propios, nota y lista de 30 días con edición y borrado con deshacer. |
| `lib/widgets/emotion_style.dart` | Colores de la escala (violetas), colores de cada estado en la gráfica y círculo con el número. |
| `lib/widgets/emotion_chart.dart` | Pestaña Emocional de Gráficos: media diaria de cada estado (una línea por estado) o tabla; leyenda que oculta o muestra estados. |
| `lib/charts/emotion_stats.dart` | Registros y medias por día para la gráfica. |
| `lib/utils/fullscreen.dart` | Gira a horizontal y oculta las barras del sistema (y lo deshace). |
| `test/emotion_test.dart` | Pruebas del estado emocional y de la pantalla completa. |

### Modificados
| Archivo | Cambio |
| --- | --- |
| `lib/screens/start_screen.dart` | El hueco de Sueño se reparte entre Sueño y Emocional (uno encima del otro o, si el hueco es ancho, uno al lado del otro). Tecla 0 → Emocional. |
| `lib/screens/charts_screen.dart` | Tercera pestaña (Emocional) y modo pantalla completa: botón en la barra, horizontal, sin barras del sistema, mismos filtros; «Atrás» sale de la pantalla completa. |
| `lib/widgets/bowel_chart.dart` | Parámetro `fullscreen` (oculta los controles, conserva lo elegido). |
| `lib/screens/history_screen.dart` | Pestaña Emocional. |
| `lib/screens/settings_screen.dart` | Enlace a Emocional. |
| `lib/state/app_controller.dart` | Estado emocional: `saveEmotion`, `deleteEmotion`, `restoreEmotion`, `addEmotion`, `removeEmotion`, `emotionsOn`, nombres…; incluido en `deleteAll` y `replaceAll`. |
| `lib/data/stores.dart`, `lib/main.dart` | `EmotionStore` y archivo `hope_emocional.json`. |
| `lib/data/backup.dart`, `lib/data/merge.dart`, `lib/export/backup_flow.dart` | Copia formato 6 y combinación del estado emocional. |
| `lib/export/full_export_html.dart` | Apartado Estado emocional del informe completo. |
| `lib/l10n/strings.dart` | Textos nuevos en español e inglés. |
| `lib/core/version.dart`, `pubspec.yaml` | Versión 0.6.0 (+6). |
| `.github/workflows/compilar.yml` | En las ramas `version-…`, el APK queda también en una versión en borrador (`borrador-X.Y.Z`). |
| `test/*` | Inicio con 10 cuadros, formato 6, pantallas nuevas en las pruebas de desbordamiento y capturas `60_…` a `68_…`. |

## Supuestos y decisiones

1. **Versión 0.6.0**: los cambios van sobre la 0.5.0 publicada.
2. **Escala 1–5**: 1 muy poco, 2 poco, 3 moderado, 4 bastante, 5 mucho. Un estado sin tocar no se guarda (no es un 0).
3. **Varios registros al día**, cada uno con su hora.
4. **Sentimientos propios**: no se duplican nombres; los ya usados se ocultan en vez de borrarse, y cada registro guarda el nombre.
5. **Pantalla completa**: oculta los controles para dejar sitio a la gráfica; los filtros y selecciones se conservan al entrar y al salir. En el ordenador no gira nada: solo ocupa toda la ventana.
6. **Informe PDF («Generar informe»)**: sin apartado emocional en esta versión; los datos sí van en el informe completo HTML y en la copia.

## Cómo probarlo

1. **Inicio:** arriba a la derecha, Sueño y Emocional comparten el hueco.
2. **Emocional:** toca 4 en Estrés y 2 en Pena → Guardar. Aparece en la lista de hoy, en Historial → Emocional y en Gráficos → Emocional.
3. **Otro sentimiento:** «Añadir otro sentimiento» → «Ansiedad» → puntúalo y guarda.
4. **Pantalla completa:** Gráficos → elige «Semana» y quita un parámetro → icono de pantalla completa. El móvil gira a horizontal con la misma gráfica. «Atrás» vuelve con los filtros como estaban.
5. **Instalar encima de la 0.5:** los datos se conservan.
