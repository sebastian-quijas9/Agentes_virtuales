import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flutter/material.dart' hide Image;
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_lab/features/agents/data/mock_agent_repository.dart';
import 'package:nexus_lab/features/agents/domain/agent_states.dart';
import 'package:nexus_lab/features/office/data/office_layout_store.dart';
import 'package:nexus_lab/features/office/game/nexus_office_game.dart';
import 'package:nexus_lab/features/office/game/three_d/office_scene.dart';
import 'package:nexus_lab/features/office/presentation/office_screen.dart';
import 'package:nexus_lab/features/simulation/domain/agent_routine.dart';
import 'package:nexus_lab/features/tasks/domain/agent_task.dart';

import 'office_navigation_test.dart' show expectDoorCrossings;

class _Store implements OfficeLayoutStore {
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String value) async {}
}

Future<NexusOfficeGame> _game(
    {bool start = true, AgentTaskRepository? repository}) async {
  final game = NexusOfficeGame(
      agents: MockAgentRepository.agents,
      layoutStore: _Store(),
      autoStartSimulation: start,
      taskRepository: repository)
    ..updateViewport(const Size(390, 844));
  await game.onLoad();
  addTearDown(game.release);
  return game;
}

void _tick(NexusOfficeGame game, double seconds) {
  for (var i = 0; i < (seconds / .05).ceil(); i++) {
    game.update(.05);
  }
}

class _FailingTasks implements AgentTaskRepository {
  @override
  Future<List<AgentTask>> getTasks() async => throw Exception('No disponible');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'Las rutinas autónomas usan puertas y rutas reales sin cambiar el mapa ni la cámara',
      () async {
    final game = await _game();
    final target = game.camera3d.target;
    final yaw = game.camera3d.yaw, distance = game.camera3d.distance;
    final layout = game.scene.serialize();
    final visited = {
      for (final a in game.scene.agents) a.profile.id: <String>{}
    };
    var crossings = 0;
    for (var frame = 0; frame < 3600; frame++) {
      final previous = [for (final a in game.scene.agents) a.position];
      game.update(.05);
      for (var i = 0; i < previous.length; i++) {
        final agent = game.scene.agents[i], from = previous[i];
        final room = game.navigation.roomAt(agent.position);
        if (room != null) visited[agent.profile.id]!.add(room.id);
        expect((agent.position - from).length, lessThanOrEqualTo(.180001),
            reason: agent.profile.name);
        if (game.navigation.isWalkable(from)) {
          expect(
              game.navigation.segmentClear(from, agent.position,
                  ignoreFurnitureIds:
                      game.movement.interactionFurniture(agent, from)),
              isTrue,
              reason: '${agent.profile.name} atravesó un obstáculo');
        }
        if (game.navigation.roomAt(from)?.id != room?.id) {
          expectDoorCrossings([from, agent.position], game.scene.doors);
          for (final door in game.scene.doors
              .where((d) => d.guardsSegment(from, agent.position))) {
            expect(door.openness, greaterThanOrEqualTo(.9));
          }
          crossings++;
        }
      }
    }
    expect(crossings, greaterThan(10));
    expect(visited['atlas']!.length, greaterThanOrEqualTo(2));
    expect(visited['luna']!.length, greaterThanOrEqualTo(2));
    expect(game.scene.serialize(), layout);
    expect((game.camera3d.target - target).length, 0);
    expect(game.camera3d.yaw, yaw);
    expect(game.camera3d.distance, distance);
    expect(
        game.simulation.tasks.tasks.every((t) => t.status == TaskStatus.done),
        isTrue);
  });

  test(
      'ATLAS cambia a rutina social con FREE_DAY y su tarea continúa por separado',
      () async {
    final game = await _game();
    final atlas = game.scene.agents.first;
    game.update(.05);
    final taskId = game.simulation.tasks.taskForAgent('atlas')!.id;
    game.setAgentFreeDay('atlas', true);
    final position = atlas.position;
    expect(game.simulation.routines.statusFor('atlas').shiftState,
        ShiftState.freeDay);
    for (var i = 0; i < 1200; i++) {
      game.update(.05);
      expect(atlas.visualState, isNot(VisualState.working));
      if (!atlas.walking && atlas.socialState != SocialState.idle) break;
    }
    expect((atlas.position - position).length, greaterThan(2));
    expect(atlas.socialState, isNot(SocialState.idle));
    expect(['cafe', 'lounge', 'club'],
        contains(game.navigation.roomAt(atlas.position)?.id));
    _tick(game, 25);
    final task = game.simulation.tasks.taskForAgent('atlas')!;
    expect(task.id, taskId);
    expect(task.workState, WorkState.researching);
    expect(task.completedSteps, greaterThanOrEqualTo(1));
    expect(game.simulation.routines.statusFor('atlas').shiftState,
        ShiftState.freeDay);
  });

  test(
      'Pausar permite terminar rutas y conserva los controles manuales del club',
      () async {
    final game = await _game();
    game.update(.05);
    game.setSimulationRunning(false);
    final clock = game.simulation.clock.now;
    final task = game.simulation.tasks.taskForAgent('byte');
    _tick(game, 30);
    expect(game.scene.agents.every((a) => !a.walking), isTrue);
    expect(game.simulation.clock.now, clock);
    expect(identical(game.simulation.tasks.taskForAgent('byte'), task), isTrue);
    expect(game.sendToClub('byte'), isTrue);
    _tick(game, 30);
    expect(game.isDancing('byte'), isTrue);
    expect(game.simulation.clock.now, clock);
    expect(game.simulation.tasks.workStateFor('byte'), WorkState.coding);
  });

  test(
      'Una salida bloqueada espera sin teletransportar y reintenta al liberar el paso',
      () async {
    final game = await _game(start: false);
    final atlas = game.scene.agents.first;
    final door = game.scene.doors.firstWhere((d) => d.room.id == 'research');
    final obstacle = Furniture(
        id: 'blocked-routine',
        label: 'Obstáculo de prueba',
        kind: FurnitureKind.shelf,
        x: door.center.x,
        z: door.center.z,
        width: .8,
        depth: 3,
        height: 2,
        roomId: door.room.id);
    game.scene.furniture.add(obstacle);
    game.scene.revision++;
    final start = atlas.position;
    game.setSimulationRunning(true);
    game.setAgentFreeDay('atlas', true);
    _tick(game, 25);
    expect((atlas.position - start).length, 0);
    expect(game.simulation.routines.statusFor('atlas').phase,
        RoutinePhase.blocked);
    expect(game.simulation.tasks.taskForAgent('atlas')!.completedSteps, 1);
    game.scene.furniture.remove(obstacle);
    game.scene.revision++;
    _tick(game, 40);
    expect((atlas.position - start).length, greaterThan(2));
    expect(
        game.simulation.routines.statusFor('atlas').phase, RoutinePhase.active);
    expect(atlas.socialState, isNot(SocialState.idle));
  });

  test('Un repositorio de tareas fallido conserva la oficina utilizable',
      () async {
    final game = await _game(repository: _FailingTasks());
    expect(game.notice, contains('No se pudieron cargar las tareas Mock'));
    game.orbitBy(const Offset(10, 0));
    expect(game.camera3d.yaw, isNot(0));
    expect(game.sendToClub('byte'), isTrue);
  });

  testWidgets(
      'La ficha y Áreas permiten inspeccionar el trabajo, pausar y probar FREE_DAY',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    late NexusOfficeGame game;
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: OfficeScreen(layoutStore: _Store())));
      game = tester
          .widget<GameWidget<NexusOfficeGame>>(
              find.byType(GameWidget<NexusOfficeGame>))
          .game!;
      await game.toBeLoaded();
    });
    await tester.pump(const Duration(milliseconds: 100));
    game.pauseEngine();
    _tick(game, 2);
    final recorder = PictureRecorder();
    game.render(Canvas(recorder));
    recorder.endRecording().dispose();
    final label = game.renderer.agentLabels['atlas']!.center;
    expect(game.agentAt(label)?.id, 'atlas');
    await tester.tapAt(label);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('NEXUS MEDIA'), findsOneWidget);
    expect(find.text('Investigar noticias de inteligencia artificial'),
        findsOneWidget);
    expect(find.text('Trabajo: Investigando'), findsOneWidget);
    expect(find.text('Visual: Sentado'), findsOneWidget);
    expect(find.text('DEMOSTRACIÓN · DATOS MOCK'), findsOneWidget);
    expect(find.text('Relaciones'), findsOneWidget);
    expect(find.text('Rasgos de personalidad'), findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Áreas'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Simulación · MOCK'));
    await tester.tap(find.text('Simulación · MOCK'));
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const ValueKey('simulation-free-day')));
    await tester.tap(find.byKey(const ValueKey('simulation-free-day')));
    await tester.pumpAndSettle();
    expect(game.simulation.routines.statusFor('atlas').shiftState,
        ShiftState.freeDay);
    for (var i = 0; i < 1200; i++) {
      game.update(.05);
      if (!game.scene.agents.first.walking &&
          game.scene.agents.first.socialState != SocialState.idle) {
        break;
      }
    }
    await tester.pumpAndSettle();
    await tester
        .ensureVisible(find.byKey(const ValueKey('simulation-running')));
    await tester.tap(find.byKey(const ValueKey('simulation-running')));
    await tester.pumpAndSettle();
    expect(game.simulation.running, isFalse);
    await tester.ensureVisible(find.text('Ver ficha del agente'));
    await tester.tap(find.text('Ver ficha del agente'));
    await tester.pumpAndSettle();
    expect(find.text('Turno: Día libre'), findsOneWidget);
    expect(find.text('Trabajo: Investigando'), findsOneWidget);
    expect(game.scene.agents.first.visualState, isNot(VisualState.working));
    expect(game.scene.agents.first.socialState, isNot(SocialState.idle));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
