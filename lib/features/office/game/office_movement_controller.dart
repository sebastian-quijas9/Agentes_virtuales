import 'dart:math' as math;

import 'office_interactions.dart';
import 'three_d/geometry.dart';
import 'three_d/interaction_point.dart';
import 'three_d/office_navigation.dart';
import 'three_d/office_scene.dart';

class _Journey {
  _Journey(this.target, this.room, this.point, this.approach);
  final V3 target;
  final OfficeRoom room;
  final OfficeInteractionPoint? point;
  V3? approach;
  double blocked = 0, retry = 0;
  bool yielding = false;
}

/// Conserva A* y los portales existentes. Añade atraque en asientos, barrido
/// entre personajes y retroceso a un hueco seguro cuando no pueden cruzarse.
class OfficeMovementController {
  OfficeMovementController(this.scene, this.navigation, this.interactions);
  final OfficeScene scene;
  final OfficeNavigation navigation;
  final OfficeInteractions interactions;
  final Map<String, _Journey> _journeys = {};
  static const separation = .82;
  int _frame = 0;

  List<V3>? _navigate(V3 start, V3 end, List<V3> avoid) {
    if (navigation.isWalkable(start) &&
        navigation.isWalkable(end) &&
        navigation.segmentClear(start, end) &&
        avoid.every((p) => OfficeNavigation.clearOfAgent(start, end, p, .9))) {
      return [start, end];
    }
    return navigation.route(start, end, avoid: avoid);
  }

  Set<String> interactionFurniture(OfficeAgent agent, V3 from) => {
        for (final point in [
          agent.interaction,
          _journeys[agent.profile.id]?.point
        ])
          if (point?.furnitureId != null &&
              interactions.reservations.ownerOf(point!.id) ==
                  agent.profile.id &&
              (from - point.position).length < 1.8)
            point.furnitureId!,
      };

  List<V3>? _route(OfficeAgent agent, V3 target,
      {OfficeInteractionPoint? point,
      V3? approach,
      List<V3> avoid = const []}) {
    var start = agent.position;
    final prefix = <V3>[];
    final end = approach ?? target;
    List<V3>? route;
    final current = agent.interaction;
    if (current?.isSeat == true && (start - current!.position).length < 1.06) {
      final exits = interactions.validApproaches(current)
        ..sort((a, b) => (a - start).length.compareTo((b - start).length));
      V3? exit;
      for (final candidate in exits) {
        if (!avoid.every(
            (o) => OfficeNavigation.clearOfAgent(start, candidate, o, .9))) {
          continue;
        }
        final continuation = _navigate(candidate, end, avoid);
        if (continuation != null) {
          exit = candidate;
          route = continuation;
          break;
        }
      }
      if (exit == null) return null;
      prefix.add(exit);
      start = exit;
    }
    route ??= _navigate(start, end, avoid);
    if (route == null) return null;
    if (point != null &&
        approach != null &&
        (!navigation.segmentClear(approach, point.position,
                ignoreFurnitureIds: {
                  if (point.furnitureId != null) point.furnitureId!
                }) ||
            avoid.any((p) => !OfficeNavigation.clearOfAgent(
                approach, point.position, p, .9)))) {
      return null;
    }
    return [
      ...prefix,
      ...route,
      if (point != null && approach != null) point.position
    ];
  }

  bool moveTo(OfficeAgent agent, V3 target, OfficeRoom room,
      {OfficeInteractionPoint? point}) {
    if (agent.walking) return false;
    if (point != null &&
        !interactions.reservations.reserve(point.id, agent.profile.id)) {
      return false;
    }
    V3? approach;
    List<V3>? route;
    if (point != null) {
      final approaches = interactions.validApproaches(point)
        ..sort((a, b) =>
            (a - agent.position).length.compareTo((b - agent.position).length));
      if (agent.interaction?.id == point.id &&
          (agent.position - point.position).length < .01) {
        route = [agent.position];
      } else {
        for (final p in approaches) {
          route = _route(agent, point.position, point: point, approach: p);
          if (route != null) {
            approach = p;
            break;
          }
        }
      }
    } else {
      route = _route(agent, target);
    }
    if (route == null) {
      if (point != null && agent.interaction?.id != point.id) {
        interactions.reservations.release(point.id, agent.profile.id);
      }
      return false;
    }
    final endpoint = route.last;
    if (scene.agents.any((other) =>
        !identical(agent, other) &&
        ((other.position - endpoint).length < separation ||
            (other.destination != null &&
                (other.destination! - endpoint).length < separation)))) {
      if (point != null && agent.interaction?.id != point.id) {
        interactions.reservations.release(point.id, agent.profile.id);
      }
      return false;
    }
    interactions.reservations.releaseAgent(agent.profile.id, except: {
      if (agent.interaction != null) agent.interaction!.id,
      if (point != null) point.id
    });
    final journey =
        _Journey(point?.position ?? route.last, room, point, approach);
    _journeys[agent.profile.id] = journey;
    agent.follow(route, room);
    if (!agent.walking) _arrive(agent, journey);
    return true;
  }

  void _arrive(OfficeAgent agent, _Journey journey) {
    final old = agent.interaction;
    if (old != null && old.id != journey.point?.id) {
      interactions.reservations.release(old.id, agent.profile.id);
    }
    agent.interaction = journey.point;
    agent.waitingForTraffic = false;
    if (journey.point != null) agent.heading = journey.point!.heading;
    interactions.reservations.releaseAgent(agent.profile.id,
        except: {if (journey.point != null) journey.point!.id});
    _journeys.remove(agent.profile.id);
  }

  Set<String> update(double dt) {
    final arrivals = <String>{};
    final agents = [...scene.agents];
    // Cambiar el orden evita favorecer siempre al primer agente de la lista.
    if (agents.isEmpty) return arrivals;
    final offset = ((_frame++ ~/ 20) % agents.length).toInt();
    for (var i = 0; i < agents.length; i++) {
      final agent = agents[(i + offset) % agents.length];
      final goal = _journeys[agent.profile.id];
      if (goal == null) {
        agent.seatAmount =
            (agent.seatAmount + (agent.seated ? dt * 3 : -dt * 3))
                .clamp(0.0, 1.0);
        continue;
      }
      if (goal.yielding) {
        agent.seatAmount = math.max(0, agent.seatAmount - dt * 4);
      }
      if (agent.interaction?.isSeat == true &&
          agent.seatAmount > 0 &&
          agent.interaction?.id != goal.point?.id) {
        agent.seatAmount = math.max(0, agent.seatAmount - dt * 4);
        continue;
      }
      goal.retry -= dt;
      if (agent.waitingForTraffic && goal.retry > 0) continue;
      if (agent.waitingForTraffic) {
        final replanned = _replan(agent, goal);
        if (replanned != null) {
          agent.follow(replanned, goal.room);
        } else {
          _waitOrYield(agent, goal);
          continue;
        }
      }
      final previous = agent.position;
      final arrived = agent.advance(dt,
          mayAdvance: (a, b) =>
              scene.doors
                  .every((d) => d.openness >= .9 || !d.guardsSegment(a, b)) &&
              navigation.segmentClear(a, b,
                  ignoreFurnitureIds: interactionFurniture(agent, a),
                  allowEscape:
                      agent.interaction == null && !navigation.isWalkable(a)) &&
              scene.agents.every((other) =>
                  identical(agent, other) ||
                  OfficeNavigation.clearOfAgent(
                      a, b, other.position, separation)));
      if (goal.point?.isSeat == true &&
          !goal.yielding &&
          agent.interaction == null) {
        agent.seatAmount =
            (1 - (agent.position - goal.point!.position).length / .65)
                .clamp(0.0, 1.0);
        if (agent.seatAmount > 0) agent.heading = goal.point!.heading;
      }
      interactions.clearExitedSeat(agent);
      if (arrived) {
        if (goal.yielding) {
          goal.yielding = false;
          agent.waitingForTraffic = true;
          goal.retry = .5;
        } else {
          _arrive(agent, goal);
          arrivals.add(agent.profile.id);
        }
      } else if ((agent.position - previous).length < 1e-6) {
        goal.blocked += dt;
        if (goal.blocked > .75 && goal.retry <= 0) {
          final route = _replan(agent, goal);
          if (route != null) {
            agent.follow(route, goal.room);
            goal.blocked = 0;
            goal.yielding = false;
          } else {
            _waitOrYield(agent, goal);
          }
        }
      } else {
        goal.blocked = 0;
      }
    }
    return arrivals;
  }

  List<V3> _others(OfficeAgent agent) => [
        for (final other in scene.agents)
          if (!identical(agent, other)) other.position
      ];

  List<V3>? _replan(OfficeAgent agent, _Journey goal) {
    final approaches = goal.point == null
        ? <V3?>[null]
        : <V3?>{goal.approach, ...interactions.validApproaches(goal.point!)}
            .toList();
    for (final approach in approaches) {
      if (goal.point != null && approach == null) continue;
      final route = _route(agent, goal.target,
          point: goal.point, approach: approach, avoid: _others(agent));
      if (route != null) {
        goal.approach = approach;
        return route;
      }
    }
    return null;
  }

  void _waitOrYield(OfficeAgent agent, _Journey goal) {
    goal.retry = .8;
    goal.blocked = 0;
    final others = scene.agents.where((a) => !identical(a, agent)).toList()
      ..sort((a, b) => (a.position - agent.position)
          .length
          .compareTo((b.position - agent.position).length));
    if (others.isEmpty) return;
    final blocker = others.first;
    if (!blocker.walking &&
        !blocker.seated &&
        (blocker.position - agent.position).length < 2) {
      _askToStepAside(blocker, agent, goal.room);
    }
    // Uno espera, el otro retrocede o se aparta; no se empujan por la puerta.
    if (blocker.walking && agent.profile.id.compareTo(blocker.profile.id) < 0) {
      agent.waitingForTraffic = true;
      return;
    }
    final candidates = <V3>[
      for (var dx = -3.0; dx <= 3; dx += .5)
        for (var dz = -3.0; dz <= 3; dz += .5)
          if (dx * dx + dz * dz >= 1 && dx * dx + dz * dz <= 9)
            V3((agent.position.x * 2).round() / 2 + dx, 0,
                (agent.position.z * 2).round() / 2 + dz),
    ]
        .where((p) =>
            navigation.isWalkable(p) &&
            _others(agent).every((o) => (p - o).length > 1.15) &&
            scene.doors.every((d) => (p - d.center).length > 1.5))
        .toList();
    double score(V3 p) =>
        (p - agent.position).length - (p - blocker.position).length * .8;
    candidates.sort((a, b) => score(a).compareTo(score(b)));
    for (final p in candidates.take(20)) {
      final route = _navigate(agent.position, p, _others(agent));
      if (route != null) {
        agent.follow(route, goal.room);
        goal.yielding = true;
        return;
      }
    }
    agent.waitingForTraffic = true;
  }

  void _askToStepAside(
      OfficeAgent blocker, OfficeAgent requester, OfficeRoom fallback) {
    final direction = (requester.position - blocker.position).normalized;
    final candidates = <V3>[
      for (var dx = -2.0; dx <= 2; dx += .5)
        for (var dz = -2.0; dz <= 2; dz += .5)
          if (dx * dx + dz * dz >= 2.25 && dx * dx + dz * dz <= 4)
            V3((blocker.position.x * 2).round() / 2 + dx, 0,
                (blocker.position.z * 2).round() / 2 + dz),
    ]
        .where((p) =>
            navigation.isWalkable(p) &&
            _others(blocker).every((o) => (p - o).length > 1) &&
            scene.agents.every((a) =>
                identical(a, blocker) ||
                a.destination == null ||
                (a.destination! - p).length > 1) &&
            scene.doors.every((d) => (p - d.center).length > 1.5))
        .toList();
    double score(V3 p) =>
        ((p - blocker.position).dot(direction)).abs() -
        (p - requester.position).length * .15;
    candidates.sort((a, b) => score(a).compareTo(score(b)));
    for (final point in candidates.take(16)) {
      final route = _navigate(blocker.position, point, _others(blocker));
      if (route == null) continue;
      final room = navigation.roomAt(point) ?? fallback;
      _journeys[blocker.profile.id] = _Journey(point, room, null, null);
      blocker.follow(route, room);
      blocker.destinationName = 'Dejar paso';
      return;
    }
  }

  void dispose() {
    _journeys.clear();
    interactions.dispose();
  }

  /// Cancela una intención sin saltar de posición ni dejar el destino reservado.
  /// Si se interrumpe la salida de una silla, vuelve a ocuparla de forma segura.
  void cancel(OfficeAgent agent) {
    _journeys.remove(agent.profile.id);
    agent.stopWalking();
    final previous = agent.interaction;
    final keepSeat = previous?.isSeat == true &&
        (agent.position - previous!.position).length < 1.06;
    interactions.reservations
        .releaseAgent(agent.profile.id, except: {if (keepSeat) previous.id});
    if (keepSeat) {
      if ((agent.position - previous.position).length > .02) {
        final room = officeRooms.firstWhere((r) => r.id == previous.roomId);
        moveTo(agent, previous.position, room, point: previous);
      }
      return;
    }
    agent.interaction = null;
    agent.seatAmount = 0;
    if (!navigation.isWalkable(agent.position)) {
      final room = navigation.roomAt(agent.position);
      if (room == null) return;
      final candidates = <V3>[
        for (var dx = -2.0; dx <= 2; dx += .5)
          for (var dz = -2.0; dz <= 2; dz += .5)
            if (navigation.isWalkable(agent.position + V3(dx, 0, dz)))
              agent.position + V3(dx, 0, dz),
      ]..sort((a, b) =>
          (a - agent.position).length.compareTo((b - agent.position).length));
      for (final p in candidates) {
        if (moveTo(agent, p, room)) break;
      }
    }
  }
}
