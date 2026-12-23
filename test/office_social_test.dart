import 'package:flutter_test/flutter_test.dart';
import 'dart:math' as math;
import 'package:nexus_lab/features/office/game/office_movement_controller.dart';
import 'package:nexus_lab/features/social/domain/agent_relationship.dart';
import 'package:nexus_lab/features/social/domain/social_interaction.dart';
import 'office_scene_test.dart' show makeGame;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
      'La demo desarrolla encuentros, amistades y romance sin detener las tareas',
      () async {
    final game = makeGame();
    addTearDown(game.release);
    await game.onLoad();
    final layout = game.scene.serialize(), camera = game.camera3d.target;
    game.setSimulationRunning(true);
    final kinds = <SocialInteractionKind>{};
    var activeFrames = 0;
    for (var frame = 0; frame < 12000; frame++) {
      if (frame == 2000) game.setSimulatedHour(19);
      game.update(.05);
      final active = game.simulation.social!.coordinator.interactions;
      expect(active.length,
          lessThanOrEqualTo(game.socialConfig.maxConcurrentPairs));
      final participants = <String>{};
      for (final pair in active) {
        expect(participants.add(pair.firstId), isTrue);
        expect(participants.add(pair.secondId), isTrue);
        if (pair.phase != PairPhase.active) continue;
        activeFrames++;
        final a =
            game.scene.agents.firstWhere((a) => a.profile.id == pair.firstId);
        final b =
            game.scene.agents.firstWhere((a) => a.profile.id == pair.secondId);
        expect((a.position - b.position).length,
            greaterThanOrEqualTo(OfficeMovementController.separation - 1e-6));
        final facing = math.atan2(
            b.position.x - a.position.x, b.position.z - a.position.z);
        expect(math.cos(a.heading - facing), closeTo(1, 1e-6));
        expect(math.cos(b.heading - facing), closeTo(-1, 1e-6));
        if (pair.kind.isRomantic) {
          expect(
              game.simulation.social!
                  .relationshipFor(pair.firstId, pair.secondId)
                  .canShowAffection,
              isTrue);
        }
      }
    }
    final events = [
      for (final a in game.scene.agents)
        ...game.simulation.social!.eventsFor(a.profile.id)
    ];
    for (final event in events.where((e) => e.completed)) {
      kinds.add(event.kind);
    }
    expect(activeFrames, greaterThan(0));
    expect(events.where((e) => e.completed).length, greaterThan(4));
    expect(
        kinds.any((k) =>
            k == SocialInteractionKind.conversation ||
            k == SocialInteractionKind.coffeeTogether),
        isTrue);
    expect(kinds.contains(SocialInteractionKind.danceTogether), isTrue,
        reason: 'Tipos observados: $kinds');
    expect(kinds.any((k) => k.isRomantic), isTrue,
        reason: 'Tipos observados: $kinds');
    expect(game.simulation.tasks.tasks.every((t) => t.progress == 1), isTrue);
    expect(game.scene.serialize(), layout);
    expect((game.camera3d.target - camera).length, 0);
  });

  test('Cancelar un encuentro libera sus dos puntos y permite retomar rutinas',
      () async {
    final game = makeGame();
    addTearDown(game.release);
    await game.onLoad();
    game.setSimulatedHour(13);
    game.setSimulationRunning(true);
    for (var i = 0; i < 900; i++) {
      game.update(.05);
    }
    game.setSimulationRunning(false);
    for (var i = 0; i < 400 && game.scene.agents.any((a) => a.walking); i++) {
      game.update(.05);
    }
    final coordinator = game.simulation.social!.coordinator;
    final available = game.scene.agents
        .where((a) =>
            game.navigation.roomAt(a.position)?.id == 'lounge' && !a.walking)
        .toList();
    PairInteraction? pair;
    for (var i = 0; i < available.length && pair == null; i++) {
      for (var j = i + 1; j < available.length; j++) {
        if (coordinator.tryStart(
            available[i].profile.id,
            available[j].profile.id,
            SocialInteractionKind.conversation,
            game.simulation.clock.now)) {
          pair = coordinator.forAgent(available[i].profile.id);
          break;
        }
      }
    }
    expect(pair, isNotNull);
    final selected = pair!;
    final pairPoints = game.interactions.points
        .where((p) =>
            !p.isSeat &&
            [selected.firstId, selected.secondId]
                .contains(game.interactions.reservations.ownerOf(p.id)))
        .map((p) => p.id)
        .toList();
    expect(pairPoints.length, 2);
    for (var i = 0; i < 8; i++) {
      game.update(.05);
    }
    final tasks = [for (final t in game.simulation.tasks.tasks) t.progress];
    game.cancelSocialInteraction(selected.secondId);
    expect(coordinator.forAgent(selected.firstId), isNull);
    expect(coordinator.forAgent(selected.secondId), isNull);
    expect(game.simulation.routines.isSociallyHeld(selected.firstId), isFalse);
    for (var i = 0; i < 200; i++) {
      game.update(.05);
    }
    for (final id in pairPoints) {
      expect(game.interactions.reservations.ownerOf(id), isNull);
    }
    expect([for (final t in game.simulation.tasks.tasks) t.progress], tasks);
    game.setSimulationRunning(true);
    for (var i = 0; i < 400; i++) {
      game.update(.05);
    }
    expect(
        game.simulation.social!
            .eventsFor(selected.firstId)
            .any((e) => !e.completed),
        isTrue);
  });
}
