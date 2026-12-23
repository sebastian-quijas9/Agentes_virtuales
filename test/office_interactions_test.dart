import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_lab/features/agents/domain/agent_states.dart';
import 'package:nexus_lab/features/office/game/nexus_office_game.dart';
import 'package:nexus_lab/features/office/game/office_movement_controller.dart';
import 'package:nexus_lab/features/office/game/three_d/geometry.dart';
import 'package:nexus_lab/features/office/game/three_d/office_models.dart';
import 'package:nexus_lab/features/office/game/three_d/office_scene.dart';
import 'package:nexus_lab/features/simulation/domain/agent_routine.dart';
import 'package:nexus_lab/features/simulation/domain/interaction_reservations.dart';

import 'office_scene_test.dart' show makeGame;
import 'office_navigation_test.dart' show expectDoorCrossings;

void _tick(NexusOfficeGame game, double seconds) {
  for (var i = 0; i < (seconds / .05).ceil(); i++) {
    game.update(.05);
  }
}

void _finish(NexusOfficeGame game) {
  for (var i = 0; i < 1800 && game.scene.agents.any((a) => a.walking); i++) {
    game.update(.05);
  }
  expect(game.scene.agents.any((a) => a.walking), isFalse,
      reason: 'Un trayecto quedó bloqueado.');
  _tick(game, .5);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
      'Una reserva solo puede liberarla su dueño y no permite compartir asiento',
      () {
    final reservations = InteractionReservations();
    expect(reservations.reserve('chair', 'atlas'), isTrue);
    expect(reservations.reserve('chair', 'atlas'), isTrue);
    expect(reservations.reserve('chair', 'nova'), isFalse);
    expect(reservations.release('chair', 'nova'), isFalse);
    expect(reservations.ownerOf('chair'), 'atlas');
    expect(reservations.release('chair', 'atlas'), isTrue);
    expect(reservations.reserve('chair', 'nova'), isTrue);
    reservations.releaseAgent('nova');
    expect(reservations.owners, isEmpty);
  });

  test('Cada trabajador llega a una silla asignada y mira hacia su escritorio',
      () async {
    final game = makeGame();
    addTearDown(game.release);
    await game.onLoad();
    for (final agent in game.scene.agents) {
      expect(game.interactions.workstationFor(agent.profile.id), isNotNull,
          reason: '${agent.profile.name} no tiene estación asignada.');
    }
    game.setSimulationRunning(true);
    game.update(.05);
    _finish(game);
    for (final agent
        in game.scene.agents.where((a) => a.profile.id != 'luna')) {
      final point = game.interactions.workstationFor(agent.profile.id)!;
      expect(agent.interaction?.id, point.id, reason: agent.profile.name);
      expect(agent.visualState, VisualState.sitting,
          reason: agent.profile.name);
      expect(agent.seatAmount, 1);
      expect(agent.workingAtDesk, isTrue);
      expect(
          game.interactions.reservations.ownerOf(point.id), agent.profile.id);
      final desk = game.scene.furniture
          .where(
              (f) => f.roomId == point.roomId && f.kind == FurnitureKind.desk)
          .toList()
        ..sort((a, b) => (a.position - point.position)
            .length
            .compareTo((b.position - point.position).length));
      final forward = const V3(0, 0, 1).rotatedY(agent.heading);
      expect(forward.dot((desk.first.position - agent.position).normalized),
          greaterThan(.9));
    }
    final atlas = game.scene.agents.first;
    final first = OfficeModels.agent(atlas, .01),
        second = OfficeModels.agent(atlas, .21);
    expect(
        first
            .asMap()
            .entries
            .any((e) => (e.value.center - second[e.key].center).length > .005),
        isTrue);
  });

  test('Dos agentes no reservan la misma silla y el segundo encuentra otra',
      () {
    final game = makeGame();
    addTearDown(game.release);
    final atlas = game.scene.agents.first, nova = game.scene.agents[1];
    final point = game.interactions.workstationFor('atlas')!;
    final room = officeRooms.firstWhere((r) => r.id == point.roomId);
    expect(game.movement.moveTo(atlas, point.position, room, point: point),
        isTrue);
    expect(game.movement.moveTo(nova, point.position, room, point: point),
        isFalse);
    expect(
        game.routineWorld.moveToRoom('nova', room.id,
            forWork: true, activity: RoutineActivity.work),
        isTrue);
    _finish(game);
    expect(atlas.interaction?.id, isNot(nova.interaction?.id));
    expect(atlas.seated && nova.seated, isTrue);
    expect((atlas.position - nova.position).length, greaterThan(1));
  });

  test(
      'NOVA se levanta, libera el puesto y utiliza una silla libre de cafetería',
      () async {
    final game = makeGame();
    addTearDown(game.release);
    await game.onLoad();
    game.setSimulationRunning(true);
    game.update(.05);
    _finish(game);
    game.setSimulationRunning(false);
    final nova = game.scene.agents.firstWhere((a) => a.profile.id == 'nova');
    final old = nova.interaction!.id;
    expect(
        game.routineWorld.moveToRoom('nova', 'cafe',
            forWork: false, activity: RoutineActivity.coffee),
        isTrue);
    game.simulation.routines.manualActivity(
        'nova', RoutineActivity.coffee, 'cafe', game.simulation.clock.now);
    final start = nova.position;
    game.update(.05);
    expect((nova.position - start).length, lessThanOrEqualTo(.180001));
    _finish(game);
    expect(game.interactions.reservations.ownerOf(old), isNull);
    expect(nova.seated, isTrue);
    expect(nova.interaction?.roomId, 'cafe');
    expect(nova.socialState, SocialState.coffee);
  });

  test('FREE_DAY interrumpe el puesto sin alterar la tarea y libera la silla',
      () async {
    final game = makeGame();
    addTearDown(game.release);
    await game.onLoad();
    game.setSimulationRunning(true);
    game.update(.05);
    _finish(game);
    final atlas = game.scene.agents.first;
    final seat = atlas.interaction!.id;
    final task = game.simulation.tasks.taskForAgent('atlas')!;
    game.setAgentFreeDay('atlas', true);
    _tick(game, 20);
    expect(game.interactions.reservations.ownerOf(seat), isNull);
    expect(atlas.workingAtDesk, isFalse);
    expect(atlas.socialState, isNot(SocialState.idle));
    expect(game.simulation.tasks.taskForAgent('atlas')!.id, task.id);
    expect(game.simulation.tasks.taskForAgent('atlas')!.completedSteps,
        greaterThanOrEqualTo(task.completedSteps));
  });

  test('Interrumpir la llegada al puesto no deja reservas huérfanas', () async {
    final game = makeGame();
    addTearDown(game.release);
    await game.onLoad();
    game.setSimulationRunning(true);
    game.update(.01);
    final point = game.interactions.workstationFor('atlas')!;
    expect(game.interactions.reservations.ownerOf(point.id), 'atlas');
    game.setAgentFreeDay('atlas', true);
    _tick(game, 20);
    expect(game.interactions.reservations.ownerOf(point.id), isNull);
    expect(
        game.interactions.reservations.owners.values
            .where((id) => id == 'atlas')
            .length,
        1);
    game.release();
    expect(game.interactions.reservations.owners, isEmpty);
  });

  test('Sin sillas libres se utiliza una zona alternativa de café', () {
    final game = makeGame();
    addTearDown(game.release);
    for (final point in game.interactions.points
        .where((p) => p.roomId == 'cafe' && p.isSeat)) {
      game.interactions.reservations.reserve(point.id, 'ocupado');
    }
    expect(
        game.routineWorld.moveToRoom('nova', 'cafe',
            forWork: false, activity: RoutineActivity.coffee),
        isTrue);
    game.simulation.routines.manualActivity(
        'nova', RoutineActivity.coffee, 'cafe', game.simulation.clock.now);
    _finish(game);
    final nova = game.scene.agents[1];
    expect(nova.interaction?.isSeat, isFalse);
    expect(nova.interaction?.roomId, 'cafe');
    expect(nova.socialState, SocialState.coffee);
  });

  test(
      'Las rutinas sostenidas mantienen separación y no acumulan esperas permanentes',
      () async {
    final game = makeGame();
    addTearDown(game.release);
    await game.onLoad();
    game.setSimulationRunning(true);
    final stopped = {for (final a in game.scene.agents) a.profile.id: 0.0};
    for (var frame = 0; frame < 6000; frame++) {
      final previous = [for (final a in game.scene.agents) a.position];
      game.update(.05);
      for (var i = 0; i < previous.length; i++) {
        final a = game.scene.agents[i];
        stopped[a.profile.id] =
            a.walking && (previous[i] - a.position).length < 1e-7
                ? stopped[a.profile.id]! + .05
                : 0;
        expect(stopped[a.profile.id], lessThan(20),
            reason: 'Espera permanente de ${a.profile.name}');
        for (var j = i + 1; j < previous.length; j++) {
          expect((a.position - game.scene.agents[j].position).length,
              greaterThanOrEqualTo(OfficeMovementController.separation - 1e-6),
              reason:
                  'Solapamiento entre ${a.profile.name} y ${game.scene.agents[j].profile.name}');
        }
      }
    }
  });

  test('Una persona detenida también se aparta para dejar pasar', () {
    final game = makeGame();
    addTearDown(game.release);
    final a = game.scene.agents[0], b = game.scene.agents[1];
    // Cerrar los extremos obliga a resolver el encuentro localmente, sin
    // rodear toda la planta por otro pasillo.
    for (final z in [18.0, 30.0]) {
      game.scene.furniture.add(Furniture(
          id: 'traffic-barrier-$z',
          label: 'Barrera de prueba',
          kind: FurnitureKind.shelf,
          x: 16.5,
          z: z,
          width: 3,
          depth: .5,
          height: 2,
          roomId: 'design'));
    }
    game.scene.revision++;
    a.position = const V3(16.5, 0, 20);
    b.position = const V3(16.5, 0, 23);
    const goal = V3(16.5, 0, 28);
    expect(game.movement.moveTo(a, goal, officeRooms[2]), isTrue);
    for (var i = 0; i < 1000 && a.walking; i++) {
      game.update(.05);
      expect((a.position - b.position).length,
          greaterThanOrEqualTo(OfficeMovementController.separation - 1e-6));
    }
    expect(a.walking, isFalse);
    expect((a.position - goal).length, lessThan(.1));
    expect((b.position - const V3(16.5, 0, 23)).length, greaterThan(1));
  });

  test('El club permite bailar y conversar sin forzar la misma animación', () {
    final game = makeGame();
    addTearDown(game.release);
    expect(game.sendToClub('byte'), isTrue);
    expect(game.sendToClub('nova', activity: RoutineActivity.chatting), isTrue);
    _finish(game);
    final byte = game.scene.agents.firstWhere((a) => a.profile.id == 'byte');
    final nova = game.scene.agents.firstWhere((a) => a.profile.id == 'nova');
    expect(byte.inClub && nova.inClub, isTrue);
    expect(byte.dancing, isTrue);
    expect(nova.dancing, isFalse);
    expect(nova.socialState, SocialState.chatting);
    expect(byte.interaction!.id, isNot(nova.interaction!.id));
    final old = byte.interaction!.id;
    expect(game.returnFromClub('byte'), isTrue);
    _finish(game);
    expect(byte.dancing, isFalse);
    expect(game.interactions.reservations.ownerOf(old), isNull);
  });

  for (final narrowDoor in [false, true]) {
    test(
        narrowDoor
            ? 'Dos agentes resuelven un encuentro opuesto en una puerta'
            : 'Dos agentes ceden el paso en un pasillo sin solaparse ni quedar bloqueados',
        () {
      final game = makeGame();
      addTearDown(game.release);
      final a = game.scene.agents[0], b = game.scene.agents[1];
      a.position = narrowDoor ? const V3(44, 0, 22) : const V3(16.5, 0, 20);
      b.position = narrowDoor ? const V3(46.5, 0, 22) : const V3(16.5, 0, 25);
      final firstGoal =
          narrowDoor ? const V3(46.5, 0, 24.5) : const V3(16.5, 0, 28.5);
      final secondGoal =
          narrowDoor ? const V3(43.8, 0, 20.5) : const V3(16.5, 0, 15.5);
      expect(game.movement.moveTo(a, firstGoal, officeRooms[2]), isTrue);
      expect(game.movement.moveTo(b, secondGoal, officeRooms[2]), isTrue);
      var minimum = double.infinity;
      for (var i = 0; i < 1600 && (a.walking || b.walking); i++) {
        final previousA = a.position, previousB = b.position;
        game.update(.05);
        minimum = math.min(minimum, (a.position - b.position).length);
        expectDoorCrossings([previousA, a.position], game.scene.doors);
        expectDoorCrossings([previousB, b.position], game.scene.doors);
      }
      expect(minimum,
          greaterThanOrEqualTo(OfficeMovementController.separation - 1e-6));
      expect(a.walking || b.walking, isFalse);
      expect((a.position - firstGoal).length, lessThan(.1));
      expect((b.position - secondGoal).length, lessThan(.1));
    });
  }
}
