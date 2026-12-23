import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_lab/features/agents/data/mock_agent_repository.dart';
import 'package:nexus_lab/features/agents/domain/agent_personality.dart';
import 'package:nexus_lab/features/agents/domain/agent_states.dart';
import 'package:nexus_lab/features/simulation/application/agent_routine_controller.dart';
import 'package:nexus_lab/features/simulation/domain/agent_routine.dart';
import 'package:nexus_lab/features/simulation/domain/interaction_reservations.dart';
import 'package:nexus_lab/features/social/application/pair_interaction_controller.dart';
import 'package:nexus_lab/features/social/application/social_simulation_controller.dart';
import 'package:nexus_lab/features/social/data/mock_relationship_repository.dart';
import 'package:nexus_lab/features/social/domain/agent_relationship.dart';
import 'package:nexus_lab/features/social/domain/social_interaction.dart';

final _now = DateTime(2026, 1, 5, 10);

class _Random implements SocialRandom {
  _Random(this.value);
  final double value;
  @override
  double nextDouble() => value;
}

class _World implements SocialInteractionWorld, RoutineWorld {
  final actors = <SocialActor>[
    for (final id in ['nova', 'luna', 'atlas', 'echo'])
      SocialActor(
          id: id,
          roomId: 'cafe',
          available: true,
          activity: RoutineActivity.coffee)
  ];
  bool ready = true, valid = true, deny = false;
  int prepared = 0, faces = 0;
  final released = <String>[];
  final moves = <(String, String)>[];
  @override
  List<SocialActor> get socialActors => actors;
  @override
  SocialSpaceLease? reservePair(
      String id, String first, String second, SocialInteractionKind kind) {
    if (deny) return null;
    prepared++;
    return SocialSpaceLease(id, 'cafe');
  }

  @override
  bool isReady(PairInteraction pair) => ready;
  @override
  bool isValid(PairInteraction pair) => valid;
  @override
  void faceEachOther(PairInteraction pair) {
    faces++;
  }

  @override
  void releasePair(PairInteraction pair) {
    released.add(pair.id);
  }

  @override
  bool isWalking(String id) => false;
  @override
  String roomName(String id) => id;
  @override
  bool moveToRoom(String id, String room,
      {required bool forWork, RoutineActivity? activity}) {
    moves.add((id, room));
    return true;
  }
}

void main() {
  test(
      'La personalidad tiene compatibilidad simétrica y modifica las decisiones sociales',
      () {
    const a = AgentPersonality(
        sociability: .9,
        socialEnergy: .9,
        shyness: .1,
        creativity: .9,
        humor: .9,
        romanticism: .9);
    const b = AgentPersonality(
        sociability: .1,
        socialEnergy: .1,
        shyness: .9,
        creativity: .1,
        humor: .1,
        romanticism: .1);
    expect(a.compatibilityWith(a), closeTo(1, 1e-8));
    expect(a.compatibilityWith(b), b.compatibilityWith(a));
    expect(a.compatibilityWith(b), lessThan(.3));
    expect(a.invitationChance, greaterThan(b.invitationChance));
    const policy = RoutinePolicy();
    final luna = MockAgentRepository.agents.last;
    final plan = policy.choose(
        agent: luna,
        shift: ShiftState.freeDay,
        work: WorkState.researching,
        time: _now,
        cycle: 6);
    final depleted = policy.choose(
        agent: luna,
        shift: ShiftState.freeDay,
        work: WorkState.researching,
        time: _now,
        cycle: 6,
        socialEnergy: .1);
    expect(plan.activity, RoutineActivity.coffee);
    expect(depleted.activity, RoutineActivity.resting);
  });

  test('El orden de los IDs no altera la dirección del interés romántico', () {
    final relation = AgentRelationship(
        firstId: 'nova',
        secondId: 'atlas',
        interestFromFirst: 78,
        interestFromSecond: 12);
    expect(relation.firstId, 'atlas');
    expect(relation.interestFrom('nova'), 78);
    expect(relation.interestFrom('atlas'), 12);
    expect(relation.key, AgentRelationship.keyFor('nova', 'atlas'));
    expect(() => relation.other('unknown'), throwsArgumentError);
    expect(() => AgentRelationship(firstId: 'nova', secondId: 'nova'),
        throwsArgumentError);
  });

  test('Unos pocos encuentros no convierten a todos en amigos ni parejas', () {
    var rel = AgentRelationship(firstId: 'atlas', secondId: 'luna');
    for (var i = 0; i < 6; i++) {
      rel = rel.afterInteraction(
          kind: SocialInteractionKind.conversation,
          at: _now,
          compatibility: .9,
          firstRomanticism: .9,
          secondRomanticism: .9,
          positive: true);
    }
    expect(rel.affinity, greaterThan(12));
    expect(rel.affinity, lessThan(35));
    expect(rel.isFriend, isFalse);
    expect(rel.hasMutualInterest, isFalse);
    expect(rel.romanticBond, isFalse);
    final neutral = rel.afterInteraction(
        kind: SocialInteractionKind.conversation,
        at: _now,
        compatibility: .3,
        firstRomanticism: .9,
        secondRomanticism: .9,
        positive: false);
    expect(neutral.affinity, lessThan(rel.affinity));
    expect(() => rel.events.clear(), throwsUnsupportedError);
  });

  test(
      'La amistad crece con una historia larga sin imponer atracción recíproca',
      () {
    var relation = AgentRelationship(firstId: 'atlas', secondId: 'nova');
    for (var i = 0; i < 30; i++) {
      relation = relation.afterInteraction(
          kind: SocialInteractionKind.conversation,
          at: _now.add(Duration(minutes: i * 120)),
          compatibility: .8,
          firstRomanticism: .9,
          secondRomanticism: .1,
          positive: true);
    }
    expect(relation.isFriend, isTrue);
    expect(relation.hasMutualInterest, isFalse);
    expect(relation.interestFrom('nova'), 0);
    expect(relation.romanticBond, isFalse);
    expect(relation.events.length, 24);
  });

  test(
      'Abrazos y besos requieren ambos intereses, confianza e historia compartida',
      () {
    final oneSided = AgentRelationship(
        firstId: 'atlas',
        secondId: 'nova',
        affinity: 90,
        trust: 90,
        friendship: 90,
        interestFromFirst: 90,
        interestFromSecond: 10,
        completedInteractions: 20);
    expect(oneSided.canShowAffection, isFalse);
    for (final kind in [
      SocialInteractionKind.hug,
      SocialInteractionKind.kiss
    ]) {
      expect(
          () => oneSided.afterInteraction(
              kind: kind,
              at: _now,
              compatibility: 1,
              firstRomanticism: 1,
              secondRomanticism: 1,
              positive: true),
          throwsStateError);
    }
    final mutual = MockRelationshipRepository.seedRelationships().first;
    expect(mutual.canShowAffection, isTrue);
    final progressed = mutual.afterInteraction(
        kind: SocialInteractionKind.hug,
        at: _now,
        compatibility: .95,
        firstRomanticism: .9,
        secondRomanticism: .9,
        positive: true);
    expect(progressed.romanticBond, isTrue);
    expect(
        progressed.interestFromFirst - mutual.interestFromFirst, lessThan(1));
  });

  test('Un agente no puede pertenecer a dos encuentros simultáneos', () {
    final world = _World(), held = <String>{}, ended = <bool>[];
    final controller = PairInteractionController(
        world: world,
        relationshipFor: (a, b) => AgentRelationship(firstId: a, secondId: b),
        onHold: held.addAll,
        onRelease: (ids) => held.removeAll(ids),
        onEnded: (pair, now, completed, reason) => ended.add(completed));
    expect(
        controller.tryStart(
            'nova', 'luna', SocialInteractionKind.conversation, _now),
        isTrue);
    expect(
        controller.tryStart(
            'atlas', 'nova', SocialInteractionKind.conversation, _now),
        isFalse);
    expect(
        controller.tryStart(
            'luna', 'echo', SocialInteractionKind.coffeeTogether, _now),
        isFalse);
    expect(held, containsAll(['nova', 'luna']));
    expect(
        controller.tryStart(
            'atlas', 'echo', SocialInteractionKind.conversation, _now),
        isTrue);
    controller.cancelAll(_now);
    expect(held, isEmpty);
    expect(world.released.length, 2);
    expect(ended, [false, false]);
  });

  test('No se reservan lugares ni se bloquean rutinas para romance unilateral',
      () {
    final world = _World(), held = <String>{};
    final controller = PairInteractionController(
        world: world,
        relationshipFor: (a, b) => AgentRelationship(
            firstId: a,
            secondId: b,
            trust: 90,
            friendship: 90,
            completedInteractions: 12,
            interestFromFirst: 90,
            interestFromSecond: 5),
        onHold: held.addAll,
        onRelease: held.removeAll,
        onEnded: (a, b, c, d) {});
    expect(
        controller.tryStart('nova', 'luna', SocialInteractionKind.kiss, _now),
        isFalse);
    expect(world.prepared, 0);
    expect(held, isEmpty);
  });

  test(
      'La duración empieza cuando ambos llegan; una cancelación libera a los dos',
      () {
    final world = _World()..ready = false;
    final held = <String>{}, outcomes = <bool>[];
    final controller = PairInteractionController(
        world: world,
        relationshipFor: (a, b) => AgentRelationship(firstId: a, secondId: b),
        onHold: held.addAll,
        onRelease: held.removeAll,
        onEnded: (a, b, c, d) => outcomes.add(c));
    controller.tryStart(
        'nova', 'luna', SocialInteractionKind.conversation, _now);
    controller.update(10, _now);
    expect(outcomes, isEmpty);
    world.ready = true;
    controller.update(.1, _now);
    expect(controller.forAgent('nova')!.phase, PairPhase.active);
    controller.update(17, _now);
    expect(outcomes, isEmpty);
    controller.update(1, _now);
    expect(outcomes, [true]);
    expect(held, isEmpty);
    expect(world.faces, greaterThan(0));
    controller.tryStart(
        'nova', 'luna', SocialInteractionKind.conversation, _now);
    expect(controller.cancelForAgent('luna', _now), isTrue);
    expect(controller.forAgent('nova'), isNull);
    expect(held, isEmpty);
    expect(controller.cancelForAgent('nova', _now), isFalse);
    expect(outcomes, [true, false]);
  });

  test('Un encuentro inaccesible caduca sin recompensar la afinidad', () {
    final world = _World()..ready = false;
    final held = <String>{}, outcomes = <bool>[];
    final controller = PairInteractionController(
        world: world,
        config: const SocialConfig(gatherTimeout: 3),
        relationshipFor: (a, b) => AgentRelationship(firstId: a, secondId: b),
        onHold: held.addAll,
        onRelease: held.removeAll,
        onEnded: (a, b, c, d) => outcomes.add(c));
    controller.tryStart(
        'nova', 'luna', SocialInteractionKind.conversation, _now);
    controller.update(4, _now);
    expect(outcomes, [false]);
    expect(held, isEmpty);
    expect(world.released.length, 1);
  });

  test('Las probabilidades y los tiempos de espera son controlables', () {
    final world = _World();
    final profiles = MockAgentRepository.agents
        .where((a) => ['nova', 'luna'].contains(a.id))
        .toList();
    world.actors.removeWhere((a) => !profiles.any((p) => p.id == a.id));
    final routines = AgentRoutineController(
        agents: profiles, world: world, workStateFor: (_) => WorkState.idle);
    final controller = SocialSimulationController(
        agents: profiles,
        world: world,
        routines: routines,
        random: _Random(0),
        config: const SocialConfig(romanceProbability: 1));
    controller
        .loadRelationships(MockRelationshipRepository.seedRelationships());
    controller.update(6, _now);
    expect(controller.coordinator.forAgent('nova')!.kind,
        SocialInteractionKind.hug);
    expect(routines.isSociallyHeld('nova'), isTrue);
    controller.update(.1, _now);
    controller.update(3, _now);
    expect(controller.relationshipFor('nova', 'luna').romanticBond, isTrue);
    expect(routines.isSociallyHeld('nova'), isFalse);
    controller.update(6, _now);
    expect(controller.coordinator.interactions, isEmpty);
    expect(world.prepared, 1);
    expect(controller.eventsFor('nova').length, 1);
  });

  test('La semilla reproduce el azar; un rechazo no genera amistad', () {
    final first = SeededSocialRandom(27), second = SeededSocialRandom(27);
    expect([for (var i = 0; i < 20; i++) first.nextDouble()],
        [for (var i = 0; i < 20; i++) second.nextDouble()]);
    final world = _World();
    final profiles = MockAgentRepository.agents
        .where((a) => ['nova', 'luna'].contains(a.id))
        .toList();
    world.actors.removeWhere((a) => !profiles.any((p) => p.id == a.id));
    final routines = AgentRoutineController(
        agents: profiles, world: world, workStateFor: (_) => WorkState.idle);
    final controller = SocialSimulationController(
        agents: profiles, world: world, routines: routines, random: _Random(1));
    controller.update(6, _now);
    expect(world.prepared, 0);
    expect(controller.relationshipsFor('nova'), isEmpty);
  });

  test('Las reservas de pareja son atómicas frente a otro ocupante', () {
    final reservations = InteractionReservations();
    reservations.reserve('coffee-b', 'echo');
    expect(reservations.reserveAll({'coffee-a': 'nova', 'coffee-b': 'luna'}),
        isFalse);
    expect(reservations.ownerOf('coffee-a'), isNull);
    expect(reservations.ownerOf('coffee-b'), 'echo');
    reservations.release('coffee-b', 'echo');
    expect(reservations.reserveAll({'coffee-a': 'nova', 'coffee-b': 'luna'}),
        isTrue);
    reservations.releaseAgent('nova');
    reservations.releaseAgent('luna');
    expect(reservations.owners, isEmpty);
  });

  test('Un vínculo puede enfriarse sin conservar permisos románticos inválidos',
      () {
    final relation = AgentRelationship(
        firstId: 'nova',
        secondId: 'luna',
        trust: 60,
        friendship: 55,
        interestFromFirst: 65,
        interestFromSecond: 65,
        completedInteractions: 4,
        romanticBond: true);
    final next = relation.afterInteraction(
        kind: SocialInteractionKind.conversation,
        at: _now,
        compatibility: .8,
        firstRomanticism: .9,
        secondRomanticism: .9,
        positive: false);
    expect(next.romanticBond, isFalse);
    expect(next.canShowAffection, isFalse);
    expect(next.trust, lessThan(relation.trust));
  });

  test('Perder el interés mutuo interrumpe el gesto y libera a ambos', () {
    final world = _World(), held = <String>{}, outcomes = <bool>[];
    var relation = MockRelationshipRepository.seedRelationships().first;
    final controller = PairInteractionController(
        world: world,
        relationshipFor: (a, b) => relation,
        onHold: held.addAll,
        onRelease: held.removeAll,
        onEnded: (a, b, c, d) => outcomes.add(c));
    expect(
        controller.tryStart('nova', 'luna', SocialInteractionKind.kiss, _now),
        isTrue);
    controller.update(.1, _now);
    relation = AgentRelationship(
        firstId: 'nova',
        secondId: 'luna',
        trust: 90,
        friendship: 90,
        interestFromFirst: 90,
        interestFromSecond: 0,
        completedInteractions: 12);
    controller.update(.1, _now);
    expect(controller.interactions, isEmpty);
    expect(held, isEmpty);
    expect(world.released.length, 1);
    expect(outcomes, [false]);
  });

  test(
      'Una cancelación vuelve a posicionar la rutina y respeta el cambio de turno',
      () {
    final world = _World();
    final profiles = MockAgentRepository.agents
        .where((a) => ['nova', 'luna'].contains(a.id))
        .toList();
    final routines = AgentRoutineController(
        agents: profiles, world: world, workStateFor: (_) => WorkState.writing);
    routines.setShift('nova', ShiftState.freeDay, _now);
    routines.update(.1, _now);
    final before = world.moves.length;
    routines.holdForSocial(['nova', 'luna']);
    routines.update(100, _now);
    expect(world.moves.length, before);
    routines.releaseFromSocial(['nova', 'luna']);
    routines.update(.1, _now);
    expect(world.moves.length, greaterThan(before));
    routines.holdForSocial(['nova', 'luna']);
    routines.setShift('nova', ShiftState.onDuty, _now);
    routines.releaseFromSocial(['nova', 'luna']);
    routines.update(.1, DateTime(2026, 1, 5, 9));
    expect(routines.statusFor('nova').plan.activity, RoutineActivity.work);
    expect(world.moves, contains(('nova', 'writing')));
    expect(routines.isSociallyHeld('luna'), isFalse);
  });
}
