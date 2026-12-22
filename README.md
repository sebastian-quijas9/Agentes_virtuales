# NEXUS LAB 0.3 — Campus isométrico explorable (Flutter + Flame)

Este paquete **reemplaza la escena 0.2**. Está pensado para extraerse **encima de un proyecto Flutter previamente creado** con nombre `nexus_lab`. El ZIP **no incluye** los proyectos nativos `ios/`, `android/`, etc.: Flutter los genera de forma estándar.

## Instalar

**Si ya tienes el proyecto de los días anteriores:**

1. Haz una copia del proyecto o un commit Git.
2. Descomprime el ZIP en la raíz de `nexus_lab/`. Acepta reemplazar `lib/main.dart`, `pubspec.yaml`, `test/widget_test.dart` y `lib/features/office/game/nexus_office_game.dart`.
3. No uses la escena antigua `OfficeMapComponent` (el archivo anterior puede quedarse, pero ya no se importa).
4. En la terminal, dentro de `nexus_lab/`:

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

**Si empiezas desde cero:**

```bash
flutter create --org com.nexuslab nexus_lab
cd nexus_lab
```

Luego extrae el contenido de este ZIP en la raíz y ejecuta los cuatro comandos de arriba.

**Nota:** `pubspec.yaml` aquí tiene el nombre `nexus_lab`. Si tu proyecto tiene otro nombre, cambia el `name:` y los imports `package:nexus_lab/` de los tests en consecuencia.

## Cómo jugar

- Arrastra con **un dedo** para recorrer el mapa.
- **Pellizca** con dos dedos para acercar y alejar.
- Usa **−, +** para el zoom manual.
- Usa el botón de **centrar** para reiniciar la cámara.
- Pulsa **Áreas** para saltar a un departamento.
- Toca el **nombre/personaje** de ATLAS, NOVA, BYTE, ECHO, VISION, OPS o LUNA para abrir su ficha simulada.
- La aplicación se adapta a vertical y horizontal; **no bloquea orientación**.

## Qué incluye

- **Flame 1.38.2**, con cámara `MaxViewport` y zoom/pan controlado por gestos Flutter.
- Mapa isométrico original 2.5D, más grande que la pantalla (3800 × 2010 px de coordenadas lógicas).
- Dirección, Reuniones, Investigación, Diseño, Redacción, Desarrollo, QA, Operaciones, Cafetería, Lounge, NEXUS Club.
- Oficina moderna con madera clara, cristal, alfombras, vegetación y sombras suaves.
- Arte suavizado a doble resolución y mobiliario organizado por profundidad.
- Siete personajes en componentes separados con etiquetas.
- Fichas con rol, departamento, trabajo, estado social, tarea, personalidad e historial.
- `AgentRepository` y `MockAgentRepository`, preparados para reemplazarse por un repositorio API.
- Tests unitarios básicos sin necesidad de conectarse a servicios externos.

## Limitaciones deliberadas de esta versión

- Los personajes tienen una animación sutil de respiración. El botón de caminar enfoca a ATLAS y alterna un recorrido corto; todavía no hay pathfinding ni colisiones.
- El suelo está precalculado y los muebles se dibujan desde un atlas compartido con profundidad independiente. No se deben usar los píxeles como fuente de lógica del juego.
- Es **2.5D isométrico**, no 3D real con rotación libre de cámara.
- Toda la actividad de los agentes es **mock** y no ejecuta IA ni publica contenido.
- El mapa incluye estructuras de habitaciones abiertas para favorecer la visibilidad; la distribución de las salas podrá evolucionar.

## Arquitectura

```
lib/
  main.dart
  features/
    office/
      game/nexus_office_game.dart
      presentation/office_screen.dart
    agents/
      domain/agent_profile.dart
      data/mock_agent_repository.dart
      presentation/agent_detail_sheet.dart
assets/images/
  nexus_world.png
  office_floor.png
  office_objects.png
  office_scene.json
  agent_*.png
  agent_*_label.png
```

`NexusOfficeGame`: proyección tile→mundo, cámara, agentes. 
`OfficeScreen`: gestos, HUD, navegación y modal.
`AgentRepository`: contrato para la futura API de Spring Boot.

## Regenerar los recursos originales

Opcional, solo para desarrollo del arte:

```bash
python3 -m pip install pillow
python3 tools/generate_iso_art.py
```

No necesitas Python ni Pillow para ejecutar Flutter.

El generador conserva el mundo de 3800 × 2010 y la proyección original. Produce
`office_floor.png` (suelo), `office_objects.png` (atlas con margen entre objetos)
y `office_scene.json` (recortes, posiciones y profundidad). `nexus_world.png` es
una composición para revisar el arte; Flame utiliza las capas para intercalar
agentes y muebles. Los siete avatares también se regeneran en cada ejecución.

## Si la imagen aparece girada

En la versión anterior se forzaba la orientación. Este `lib/main.dart` NO lo hace. Realiza un **reinicio completo** y verifica que estás ejecutando este nuevo `main.dart`.

## Compatibilidad y verificación

Para verificar cambios ejecuta `flutter analyze`, `flutter test` y
`flutter build web`. Las pruebas de la escena comprueban los límites del atlas,
su correspondencia con la proyección y la navegación hasta la ficha de un agente.
