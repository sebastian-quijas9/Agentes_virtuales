# NEXUS LAB 0.7 — Interacción física con el entorno

Oficina en Flutter y Flame con cámara orbital de 360°, exploración con gestos y
personajes articulados. La escena utiliza geometría con altura, caras y
proyección en perspectiva; los muebles y los agentes se pueden ver desde todos
los lados. Funciona en iOS, Android, escritorio y web.

## Probar la versión 0.7

Reinicia la app después de actualizar. La simulación arranca automáticamente,
con el reloj del lunes 5 de enero de 2026 a las **09:55**. Todo es local y simulado;
no se consultan noticias, no se genera contenido y no se ejecutan herramientas,
agentes de IA ni servicios Spring Boot.

1. Observa **Investigación** al iniciar: ATLAS reserva su puesto, se acerca a la
   silla y se sienta mirando al monitor. Su ficha muestra **Visual: Sentado**,
   la interacción con el puesto y su tarea de **NEXUS MEDIA** por separado.
2. Abre **Áreas → Simulación · MOCK**. Selecciona ATLAS y activa **Día libre ·
   FREE_DAY**. El cambio dura **4 horas del reloj simulado**, sin cancelar su
   tarea. Cierra Áreas para observar el desplazamiento a una actividad social.
   Si estaba caminando, termina ese trayecto antes de tomar el nuevo destino.
3. Vuelve a la ficha, también disponible con **Ver ficha del agente** en el
   panel. El trabajo puede seguir en “Investigando” mientras el personaje toma
   café, socializa, descansa o baila. Los pasos de ejemplo avanzan cada 24 segundos
   de simulación activa; al terminar se indica que no hay un resultado real.
4. En el mismo panel puedes pausar/reanudar o probar **Jornada 09:00**, **Café
   10:00**, **Descanso 13:00** y **Noche 19:00**. Los saltos de horario siempre
   avanzan, incluso al día siguiente, para conservar el orden de los eventos.
5. Prueba **Café 10:00** para ver a NOVA levantarse y utilizar una silla libre
   de cafetería. Con **Noche 19:00**, los agentes alternan baile, conversación,
   café y descanso. En la ficha de alguien dentro del club puedes elegir
   **Bailar**, **Conversar** o **Descansar** sin alterar sus tareas.

## Puestos, asientos y convivencia

Cada trabajador tiene asignada una silla del departamento correspondiente. El
catálogo se deriva del mobiliario existente, incluidas sus transformaciones
guardadas; no se reconstruye el mapa. Los puntos de trabajo orientan al agente
hacia el escritorio, y los asientos de cafetería y sofá respetan su orientación.

La reserva es exclusiva desde que comienza el trayecto. La llegada usa un punto
de aproximación libre y un tramo corto de interacción que permite ocupar solo
el mueble reservado, manteniendo las demás colisiones. Al salir, el personaje
se levanta y conserva la reserva hasta dejar libre el asiento. Si una salida
no conecta con el destino, se intenta el otro lado de la silla. Cuando no quedan
sillas de café, puede utilizar una zona alternativa de café de pie.

Las posturas reutilizan los modelos articulados 3D actuales: rodillas dobladas,
cuerpo a la altura del asiento, manos trabajando frente al monitor o taza de
café. El trabajo sentado tiene un movimiento sencillo de manos. Los sofás
ofrecen dos plazas independientes, sin compartir la posición física.

El movimiento conserva A* y las puertas. Se comprueba la separación antes de
cada paso y, al encontrar otro personaje, puede esperar, cambiar de acceso,
recalcular alrededor de él o retirarse a un lugar libre. Un personaje parado
también puede apartarse. Los destinos de la pista se reservan igual que los
asientos: estar dentro del club ya no implica bailar. Hay puntos para conversar
y sofás para descansar, conservando el DJ y los efectos existentes.

LUNA conserva su día libre inicial y tiene asignado el escritorio disponible
de Dirección para su trabajo de comunidad. Su regreso social desde el club
sigue utilizando el lounge. La ficha muestra la estación asignada incluso
cuando el personaje está de descanso.

Un segundo activo equivale a un minuto del reloj. La jornada habitual va de
09:00 a 18:00, con café de 10:00 a 11:00 y de 16:00 a 16:30, y descanso de
13:00 a 14:00. Fuera de horario se eligen actividades sociales. El turno
asignado `ON_DUTY` se conserva fuera de horario; `FREE_DAY` omite la jornada
laboral completa. LUNA empieza con día libre.

Las actividades duran al menos **30 segundos después de llegar** (35 en el
puesto y 40 bailando). Las órdenes manuales del club tienen prioridad durante
45 segundos después de llegar. Cambiar el turno o usar un horario de prueba
fuerza la siguiente decisión cuando termina la ruta actual.
Una entrada bloqueada deja al agente esperando
y se reintenta cada 20 segundos; nunca se sustituye por teletransporte. Las
rutinas autónomas no cambian la cámara. La pausa detiene reloj, tareas y nuevas
decisiones; las rutas que ya están en curso terminan y los controles manuales
siguen disponibles.

## Estados y tareas independientes

- `WorkState`: idle, researching, designing, writing, coding, testing, deploying,
  done, blocked, error. Se deriva exclusivamente de la tarea.
- `SocialState`: idle, coffee, chatting, resting, dancing, celebrating.
- `ShiftState`: onDuty, freeDay; admite una excepción temporal con caducidad.
- `VisualState`: idle, walking, working, sitting, resting, drinking, dancing.
  La postura depende de la interacción física. Solo baila quien tiene elegida
  la actividad de baile y ha llegado a su posición de la pista.

Los perfiles solo contienen identidad, departamento, área de trabajo y turno
inicial. NOVA redacta en Redacción; VISION se encarga del diseño editorial en
Diseño. ATLAS investiga para NEXUS MEDIA, BYTE desarrolla para NEXUS TOOLS y
ECHO comprueba resultados. OPS y VISION también tienen tareas de ejemplo;
LUNA no tiene tarea asignada.

`AgentTask` conserva ID, agente, proyecto, título, descripción, estado, pasos
inmutables y eventos ordenados. Los bloqueos y errores admiten reanudación sin
perder pasos. El controlador atiende la cola de cada agente y simula únicamente
tareas con origen `mock`; los snapshots de origen `remote` no se avanzan.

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

Los agentes que han elegido bailar y han llegado a la pista bailan: brazos, piernas, cadera y cabeza se
animan según un pulso de 120 BPM. Otros pueden conversar o descansar, cualquiera
que sea su departamento o estado laboral. Al quedar vacío, las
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
- `lib/features/agents/domain/agent_states.dart`: estados tipados independientes.
- `lib/features/tasks/domain/agent_task.dart`: tarea, pasos, eventos y contrato
  asíncrono `AgentTaskRepository` para sustituir la fuente de datos.
- `lib/features/tasks/data/mock_agent_task_repository.dart`: ejemplos locales.
- `lib/features/tasks/application/task_simulation_controller.dart`: avance y
  transiciones del trabajo Mock; no conoce el mundo ni los turnos.
- `lib/features/simulation/domain/`: reloj, política de horarios, planes y
  snapshots de rutina, sin dependencias de Flutter o Flame.
- `lib/features/simulation/application/`: controladores del reloj y las rutinas;
  leen el trabajo sin modificarlo y utilizan el contrato `RoutineWorld`.
- `office_routine_world.dart`: adaptador al mapa existente; elige lugares libres,
  reserva destinos y llama al mismo movimiento y navegación de los controles manuales.
- `three_d/interaction_point.dart`: posiciones de interacción, aproximaciones,
  orientación y altura del asiento.
- `office_interactions.dart`: catálogo de puestos, sillas, plazas de sofá,
  puntos sociales y pista; asignación de puestos según el departamento.
- `lib/features/simulation/domain/interaction_reservations.dart`: reservas
  exclusivas y liberación por propietario, independiente del renderizador.
- `office_movement_controller.dart`: entradas/salidas de asientos, separación,
  espera y resolución de encuentros mediante la navegación existente.
- `lib/features/office/data/office_layout_store.dart`: persistencia local.
- `lib/features/office/presentation/office_screen.dart`: gestos, controles y áreas.
- `simulation_controls.dart` y `agent_detail_sheet.dart`: panel de pruebas y
  ficha existente con estados, progreso y eventos separados.

La escena ya no necesita `nexus_world.png`, el atlas isométrico ni Python.
`tools/generate_iso_art.py` se conserva para las ilustraciones anteriores y
los retratos de las fichas. No modifica los modelos 3D.

El renderizador utiliza mallas sencillas y ordena las caras por profundidad;
no incorpora un motor de físicas ni iluminación de trazado de rayos. La
navegación usa una cuadrícula de 50 cm con obstáculos ampliados por el radio
del personaje; los tramos suavizados se vuelven a validar contra las paredes.
Los agentes siguen usando datos simulados de `MockAgentRepository`.

## Límites de esta versión

- No hay backend ni resultados de IA reales. Cambiar de turno no inicia,
  cancela ni altera tareas; pausar la demo sí pausa su avance local.
- Reloj, tareas, eventos, posiciones y turnos temporales viven solo durante la
  sesión. Reiniciar restaura la demo. Se conserva el guardado anterior del mobiliario.
- No hay avance en segundo plano ni recuperación de tiempo perdido al suspender
  la app. No se usan timers independientes del ciclo de vida de Flame.
- Las colisiones entre personajes son aproximadas y el tráfico utiliza
  heurísticas locales, no un motor de físicas completo. Si un mueble cierra
  todos los accesos, el agente espera; no se teletransporta ni atraviesa paredes.
- Las posturas son representaciones provisionales con la geometría existente,
  no un sistema de cinemática inversa. No se debe editar en caliente un mueble
  ocupado; las distribuciones guardadas se aplican antes de iniciar las rutinas.
- El club permite conversación, descanso y baile. Todavía no se implementan
  relaciones románticas, emparejamientos ni besos.
- Los ejemplos terminan tras sus tres pasos. Para volver a verlos desde el
  principio, reinicia la app. Una futura integración deberá sustituir el
  repositorio y suministrar snapshots reales, sin simular su progreso.

## Verificar

```sh
flutter analyze
flutter test
flutter build web
```

Las pruebas cubren el giro completo y la reproyección de coordenadas, selección
por rayos, colisiones de muebles girados, guardado y recuperación, deshacer,
fallos de persistencia, baile por actividad, recorridos entre todas las áreas,
cruces por puertas abiertas, entradas bloqueadas y navegación de la interfaz.
También cubren transiciones de tareas, colas, bloqueo/reanudación, snapshots
remotos, horarios, duración mínima al llegar, FREE_DAY y su caducidad, pausa,
prioridad manual y recorridos autónomos en el mapa real sin alterar la cámara.
En 0.7 también se comprueban puestos asignados, reserva y liberación de asientos,
competencia por una silla, cambios de turno antes/después de sentarse, uso de
cafetería y alternativas, baile frente a conversación, encuentros opuestos en
puertas y pasillos, personas detenidas y tráfico sostenido con siete agentes.
