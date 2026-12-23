import 'dart:math' as math;

import '../../simulation/application/agent_routine_controller.dart';
import '../../simulation/domain/agent_routine.dart';
import '../../social/domain/agent_relationship.dart';
import '../../social/domain/social_interaction.dart';
import 'office_interactions.dart';
import 'office_movement_controller.dart';
import 'three_d/interaction_point.dart';
import 'three_d/office_navigation.dart';
import 'three_d/office_scene.dart';

class _PairPlaces {
  const _PairPlaces(this.first, this.second, this.firstPoint, this.secondPoint);
  final String first, second;
  final OfficeInteractionPoint firstPoint, secondPoint;
}

/// Adaptador físico: reutiliza los puntos, reservas, rutas y tráfico de 0.7.
class OfficeSocialWorld implements SocialInteractionWorld {
  OfficeSocialWorld(
      {required this.scene,
      required this.navigation,
      required this.interactions,
      required this.movement,
      required this.routines});
  final OfficeScene scene;
  final OfficeNavigation navigation;
  final OfficeInteractions interactions;
  final OfficeMovementController movement;
  final AgentRoutineController Function() routines;
  final Map<String, _PairPlaces> _leases = {};

  OfficeAgent _agent(String id) =>
      scene.agents.firstWhere((a) => a.profile.id == id);
  bool _eligible(OfficeAgent agent, {bool allowWalking = false}) {
    final state = routines().statusFor(agent.profile.id);
    return (allowWalking || !agent.walking) &&
        !state.manual &&
        state.phase != RoutinePhase.blocked &&
        state.plan.activity != RoutineActivity.work &&
        state.plan.activity != RoutineActivity.waiting &&
        ['cafe', 'lounge', 'club']
            .contains(navigation.roomAt(agent.position)?.id);
  }

  @override
  List<SocialActor> get socialActors => [
        for (final agent in scene.agents)
          SocialActor(
              id: agent.profile.id,
              roomId: navigation.roomAt(agent.position)?.id,
              available: _eligible(agent),
              activity: routines().statusFor(agent.profile.id).plan.activity)
      ];

  @override
  SocialSpaceLease? reservePair(
      String id, String first, String second, SocialInteractionKind kind) {
    final a = _agent(first), b = _agent(second);
    if (!_eligible(a) || !_eligible(b)) return null;
    final room = navigation.roomAt(a.position);
    if (room == null || navigation.roomAt(b.position)?.id != room.id) {
      return null;
    }
    bool freeFor(OfficeInteractionPoint p, OfficeAgent actor) =>
        (interactions.reservations.ownerOf(p.id) == null ||
            interactions.reservations.ownerOf(p.id) == actor.profile.id) &&
        scene.agents.every((other) =>
            identical(other, actor) ||
            ((p.position - other.position).length > 1 &&
                (other.destination == null ||
                    (p.position - other.destination!).length > 1)));
    final points = interactions.points
        .where((p) =>
            p.roomId == room.id &&
            !p.isSeat &&
            (kind == SocialInteractionKind.danceTogether
                ? p.activities.contains(RoutineActivity.dancing)
                : p.activities.contains(RoutineActivity.chatting) ||
                    p.activities.contains(RoutineActivity.coffee)))
        .toList();
    final options =
        <(OfficeInteractionPoint, OfficeInteractionPoint, double)>[];
    for (final p in points.where((p) => freeFor(p, a))) {
      for (final q in points.where((p) => freeFor(p, b))) {
        final distance = (p.position - q.position).length;
        if (p.id == q.id ||
            distance < 1.2 ||
            distance > 3.1 ||
            !navigation.segmentClear(p.position, q.position)) {
          continue;
        }
        options.add((
          p,
          q,
          (a.position - p.position).length + (b.position - q.position).length
        ));
      }
    }
    options.sort((a, b) => a.$3.compareTo(b.$3));
    for (final option in options.take(12)) {
      final p = option.$1, q = option.$2;
      if (!interactions.reservations.reserveAll({p.id: first, q.id: second})) {
        continue;
      }
      final movedA = movement.moveTo(a, p.position, room, point: p);
      final movedB = movedA && movement.moveTo(b, q.position, room, point: q);
      if (movedA && movedB) {
        _leases[id] = _PairPlaces(first, second, p, q);
        return SocialSpaceLease(id, room.id);
      }
      if (movedA) movement.cancel(a);
      interactions.reservations.release(p.id, first);
      interactions.reservations.release(q.id, second);
      if (a.walking) return null;
    }
    return null;
  }

  @override
  bool isValid(PairInteraction pair) {
    final lease = _leases[pair.space.id];
    return lease != null &&
        _eligible(_agent(pair.firstId), allowWalking: true) &&
        _eligible(_agent(pair.secondId), allowWalking: true) &&
        interactions.reservations.ownerOf(lease.firstPoint.id) ==
            pair.firstId &&
        interactions.reservations.ownerOf(lease.secondPoint.id) ==
            pair.secondId;
  }

  @override
  bool isReady(PairInteraction pair) {
    final lease = _leases[pair.space.id];
    if (lease == null) return false;
    final a = _agent(pair.firstId), b = _agent(pair.secondId);
    return !a.walking &&
        !b.walking &&
        (a.position - lease.firstPoint.position).length < .1 &&
        (b.position - lease.secondPoint.position).length < .1;
  }

  @override
  void faceEachOther(PairInteraction pair) {
    final a = _agent(pair.firstId),
        b = _agent(pair.secondId),
        delta = _agent(pair.secondId).position - _agent(pair.firstId).position;
    a.heading = math.atan2(delta.x, delta.z);
    b.heading = math.atan2(-delta.x, -delta.z);
  }

  @override
  void releasePair(PairInteraction pair) {
    final lease = _leases.remove(pair.space.id);
    if (lease == null) return;
    movement.cancel(_agent(lease.first));
    movement.cancel(_agent(lease.second));
    interactions.reservations.release(lease.firstPoint.id, lease.first);
    interactions.reservations.release(lease.secondPoint.id, lease.second);
  }
}
