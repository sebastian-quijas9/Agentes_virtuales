# NEXUS LAB — Oficina 3D interactiva

Oficina en Flutter y Flame con cámara orbital de 360°, exploración con gestos y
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

## Explorar la oficina

Un solo modo combina giro, desplazamiento y zoom:

- **Un dedo:** arrastra horizontalmente para rodear la oficina y verticalmente
  para variar la altura de la vista. También puedes usar las dos flechas curvas.
- **Dos dedos:** arrastra para desplazar, pellizca para acercar o alejar y gira
  los dedos para cambiar el ángulo.
- **Computadora:** arrastra para girar, mantén **Mayús** mientras arrastras para
  desplazar y usa la rueda del ratón para acercar o alejar.
- El movimiento sigue la orientación de la cámara y se adapta al zoom. Su centro
  queda dentro de la planta. Cambiar el número de dedos toma una nueva referencia
  para evitar saltos de posición, giro o zoom.
- **Áreas** permite enfocar cualquier departamento o abrir la ficha de un agente.
  Un doble toque o el botón superior **Recentrar cámara** muestra toda la oficina
  de frente y ajusta el encuadre al ancho y alto disponibles, dejando libres los controles.
- Las cuatro paredes de cada área permanecen fijas al girar la cámara. Los
  frentes de cristal dejan ver el interior sin ocultar paredes.
- Los nombres de los agentes aparecen en marfil, los roles en dorado y los
  estados en verde menta. Al acercarte se muestran los tres niveles de información.

Al iniciar se recupera la distribución guardada en el dispositivo. Los controles
se concentran en explorar la oficina y consultar a los agentes.

## Puertas y recorridos

Cada habitación tiene una puerta con marco, cristal, manija y umbral. Las
puertas se abren al acercarse un agente y se cierran cuando queda libre el paso.
Los agentes esperan si una puerta aún no ha abierto lo suficiente.

**Enviar al club** y **Salir del club** generan un recorrido caminando por las
puertas y los pasillos. El planificador evita paredes, muebles y las hojas
abiertas de las puertas. Si una entrada está bloqueada, el agente permanece en
su posición y la app muestra el problema.

La cámara acompaña el recorrido; puedes retomar la exploración con cualquier
gesto. La ficha muestra el destino mientras el agente camina y se actualiza al
llegar. El baile comienza cuando alcanza su sitio dentro del club.

## NEXUS Club

El club tiene cabina 3D con tornamesas, mezcladora y pads, DJ con audífonos,
altavoces, pantalla con ecualizador animado, pista LED, focos móviles con haces
de color y bola de espejos giratoria.

Los agentes que han llegado al club bailan: brazos, piernas, cadera y cabeza se
animan según un pulso de 120 BPM. La ubicación determina la animación, incluso
si el agente tiene otro departamento o estado laboral. Al quedar vacío, las
luces y el ecualizador pasan a reposo. Las animaciones son visuales; no se
reproduce audio.

Selecciona **NEXUS Club** en **Áreas** para acercarte. En la ficha de cualquier agente puedes usar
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
  con sus paredes y cristales, compuestos una sola vez en el área animada. La caché se actualiza
  al cambiar la cámara, la distribución o la ubicación de un personaje.
- `office_navigation.dart`: rutas A*, obstáculos y validación continua de los tramos.
- `nexus_office_game.dart`: ciclo Flame, recorridos, puertas, cámara y guardado.
- `lib/features/office/data/office_layout_store.dart`: persistencia local.
- `lib/features/office/presentation/office_screen.dart`: gestos, controles y áreas.

La escena ya no necesita `nexus_world.png`, el atlas isométrico ni Python.
`tools/generate_iso_art.py` se conserva para las ilustraciones anteriores y
los retratos de las fichas. No modifica los modelos 3D.

El renderizador utiliza mallas sencillas y ordena las caras por profundidad;
no incorpora un motor de físicas ni iluminación de trazado de rayos. La
navegación usa una cuadrícula de 50 cm con obstáculos ampliados por el radio
del personaje; los tramos suavizados se vuelven a validar contra las paredes.
Los agentes siguen usando datos simulados de `MockAgentRepository`.

## Verificar

```sh
flutter analyze
flutter test
flutter build web
```

Las pruebas cubren el giro completo y la reproyección de coordenadas, selección
por rayos, colisiones de muebles girados, guardado y recuperación, deshacer,
fallos de persistencia, baile por ubicación, recorridos entre todas las áreas,
cruces por puertas abiertas, entradas bloqueadas y navegación de la interfaz.
