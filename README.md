# NEXUS LAB — Oficina 3D interactiva

Oficina en Flutter y Flame con cámara orbital de 360°, mobiliario editable y
personajes articulados. La escena utiliza geometría con altura, caras y
proyección en perspectiva; los muebles y los agentes se pueden ver desde todos
los lados. Funciona en iOS, Android, escritorio y web.

## Ejecutar

```sh
flutter pub get
flutter run
```

Si vienes de la versión con imágenes isométricas, detén y vuelve a ejecutar la
app para registrar el complemento de preferencias locales.

## Cámara y distribución

- **Girar:** arrastra horizontalmente para rodear la oficina y verticalmente
  para variar la altura de la vista. También puedes usar las dos flechas curvas.
- **Mover:** arrastra para desplazar el centro de la cámara.
- **Dos dedos:** desplaza, pellizca para acercar o alejar y gira para orbitar.
  En escritorio, la rueda del ratón cambia el zoom.
- **Amueblar:** toca un mueble y arrástralo. Las mesas se mueven como una sola
  pieza con sus patas, monitores y accesorios. Las flechas permiten ajustar la
  posición y los botones de giro rotan el mueble en pasos de 15°.
- Las huellas de los muebles respetan las paredes, el borde de la planta y los
  demás muebles. El arrastre se ajusta a incrementos de 25 cm.
- **Deshacer** recupera distribuciones anteriores. El menú superior permite
  restaurar la distribución inicial y ese cambio también se puede deshacer.
- La distribución se guarda en el dispositivo con `shared_preferences`.
  Un error de guardado aparece en pantalla con la opción de reintentar.
- **Áreas** permite enfocar cualquier departamento o abrir la ficha de un agente.
  Un doble toque o el menú superior restablece la cámara.
- Las paredes cercanas se ocultan según el ángulo para ver el interior;
  también puedes ocultarlas todas desde el menú.

## NEXUS Club

El club tiene cabina 3D con tornamesas, mezcladora y pads, DJ con audífonos,
altavoces, pantalla con ecualizador animado, pista LED, focos móviles con haces
de color y bola de espejos giratoria.

Todos los agentes dentro del club bailan: brazos, piernas, cadera y cabeza se
animan según un pulso de 120 BPM. La ubicación determina la animación, incluso
si el agente tiene otro departamento o estado laboral. Al quedar vacío, las
luces y el ecualizador pasan a reposo. Las animaciones son visuales; no se
reproduce audio.

Toca **Club** para acercarte. En la ficha de cualquier agente puedes usar
**Enviar al club** o **Salir del club** para probar la actividad del equipo.
LUNA empieza bailando. La ubicación de los agentes es una simulación de la
sesión y no se guarda como parte de la distribución del mobiliario.

## Estructura

- `lib/features/office/game/three_d/geometry.dart`: perspectiva, cámara orbital,
  rayos e intersecciones.
- `office_scene.dart`: áreas, muebles, colisiones, transformaciones y poses.
- `mesh.dart` y `office_models.dart`: modelos originales de muebles, personas y club.
- `office_renderer.dart`: proyección de caras, orden de profundidad, iluminación
  y envío de triángulos en lote a Canvas. Conserva una imagen de la geometría
  estática a la resolución del dispositivo y redibuja las animaciones junto
  con las caras de los muebles que pueden ocultarlas. La caché se actualiza
  al cambiar la cámara, la distribución o la ubicación de un personaje.
- `nexus_office_game.dart`: ciclo Flame, interacción, deshacer y guardado.
- `lib/features/office/data/office_layout_store.dart`: persistencia local.
- `lib/features/office/presentation/office_screen.dart`: gestos, controles y áreas.

La escena ya no necesita `nexus_world.png`, el atlas isométrico ni Python.
`tools/generate_iso_art.py` se conserva para las ilustraciones anteriores y
los retratos de las fichas. No modifica los modelos 3D.

El renderizador utiliza mallas sencillas y ordena las caras por profundidad;
no incorpora un motor de físicas ni iluminación de trazado de rayos. El
movimiento corto de ATLAS es demostrativo y no implementa pathfinding. Los
agentes siguen usando datos simulados de `MockAgentRepository`.

## Verificar

```sh
flutter analyze
flutter test
flutter build web
```

Las pruebas cubren el giro completo y la reproyección de coordenadas, selección
por rayos, colisiones de muebles girados, guardado y recuperación, deshacer,
fallos de persistencia, baile por ubicación y navegación de la interfaz.
