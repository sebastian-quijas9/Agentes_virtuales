import 'dart:math' as math;

import '../../simulation/domain/agent_routine.dart';
import '../../simulation/domain/interaction_reservations.dart';
import 'three_d/geometry.dart';
import 'three_d/interaction_point.dart';
import 'three_d/office_navigation.dart';
import 'three_d/office_scene.dart';

/// Catálogo derivado del mobiliario actual y reservas compartidas por todas
/// las actividades: una misma silla siempre conserva el mismo identificador.
class OfficeInteractions {
  OfficeInteractions(this.scene, this.navigation);
  final OfficeScene scene;
  final OfficeNavigation navigation;
  final reservations = InteractionReservations();
  int _revision = -1;
  final List<OfficeInteractionPoint> _points = [];
  final Map<String, String> _workstations = {};

  List<OfficeInteractionPoint> get points {
    _prepare();
    return List.unmodifiable(_points);
  }

  OfficeInteractionPoint? workstationFor(String id) {
    _prepare();
    return _points.where((p) => p.id == _workstations[id]).firstOrNull;
  }

  void _prepare() {
    if (_revision == scene.revision) return;
    _points.clear();
    _workstations.clear();
    for (final f in scene.furniture) {
      final room = officeRooms.firstWhere((r) => r.id == f.roomId);
      if (f.kind == FurnitureKind.chair) {
        final desks = scene.furniture
            .where((d) =>
                d.roomId == f.roomId &&
                d.kind == FurnitureKind.desk &&
                (d.position - f.position).length < 3.5)
            .toList()
          ..sort((a, b) => (a.position - f.position)
              .length
              .compareTo((b.position - f.position).length));
        final isWork = desks.isNotEmpty;
        final front = const V3(0, 0, -1).rotatedY(f.yaw);
        final side = const V3(1, 0, 0).rotatedY(f.yaw);
        _points.add(OfficeInteractionPoint(
            id: 'seat:${f.id}',
            furnitureId: f.id,
            roomId: f.roomId,
            label: isWork ? 'Puesto de ${room.name}' : 'Silla de ${room.name}',
            position: f.position,
            seatHeight: .745,
            heading: isWork
                ? math.atan2(desks.first.x - f.x, desks.first.z - f.z)
                : f.yaw + math.pi,
            approaches: [
              f.position + side * 1.1,
              f.position - side * 1.1,
              f.position + front * 1.1
            ],
            activities: isWork
                ? {RoutineActivity.work}
                : {
                    RoutineActivity.coffee,
                    RoutineActivity.resting,
                    RoutineActivity.chatting
                  }));
      }
      if (f.kind == FurnitureKind.sofa) {
        for (final sign in [-1.0, 1.0]) {
          final local = V3(sign * 1.05, 0, .08);
          _points.add(OfficeInteractionPoint(
              id: 'seat:${f.id}:$sign',
              furnitureId: f.id,
              roomId: f.roomId,
              label: 'Sofá de ${room.name}',
              position: f.position + local.rotatedY(f.yaw),
              seatHeight: .77,
              heading: f.yaw,
              approaches: [
                f.position + V3(sign * 1.8, 0, 1.45).rotatedY(f.yaw),
                f.position + V3(sign * 2.4, 0, .08).rotatedY(f.yaw)
              ],
              activities: {
                RoutineActivity.resting,
                RoutineActivity.chatting,
                RoutineActivity.celebrating
              }));
        }
      }
    }
    for (var i = 0; i < clubDanceSpots.length; i++) {
      final p = clubDanceSpots[i];
      _points.add(OfficeInteractionPoint(
          id: 'dance:$i',
          roomId: 'club',
          label: 'Pista de baile',
          position: p,
          approaches: [p],
          heading: -.18,
          activities: {RoutineActivity.dancing}));
    }
    // Puntos de conversación fuera de la pista, sin modificar el mapa.
    for (final room in officeRooms
        .where((r) => ['club', 'lounge', 'cafe'].contains(r.id))) {
      var index = 0;
      final anchor =
          room.id == 'club' ? V3(room.x + 6.5, 0, room.z + 14) : room.center;
      final free = <V3>[
        for (var x = room.x + 1.5; x < room.x + room.width - 1; x += 1.5)
          for (var z = room.z + 1.5; z < room.z + room.depth - 1; z += 1.5)
            if (navigation.isWalkable(V3(x, 0, z)) &&
                scene.doors.every((d) => (d.center - V3(x, 0, z)).length > 2) &&
                (room.id != 'club' || z > room.z + 13))
              V3(x, 0, z),
      ]..sort((a, b) => (a - anchor).length.compareTo((b - anchor).length));
      for (final p in free.take(6)) {
        _points.add(OfficeInteractionPoint(
            id: 'stand:${room.id}:${index++}',
            roomId: room.id,
            label: room.id == 'cafe'
                ? 'Zona de café'
                : 'Zona social de ${room.name}',
            position: p,
            approaches: [p],
            heading: 0,
            activities: {
              RoutineActivity.chatting,
              RoutineActivity.celebrating,
              if (room.id == 'cafe') RoutineActivity.coffee,
              if (room.id != 'cafe') RoutineActivity.resting
            }));
      }
    }
    for (final agent in scene.agents) {
      final home = V3(agent.profile.tileX, 0, agent.profile.tileY);
      final choices = _points
          .where((p) =>
              p.roomId == agent.profile.homeRoomId &&
              p.activities.contains(RoutineActivity.work) &&
              !_workstations.containsValue(p.id))
          .toList()
        ..sort((a, b) =>
            (a.position - home).length.compareTo((b.position - home).length));
      if (choices.isNotEmpty) {
        _workstations[agent.profile.id] = choices.first.id;
      }
    }
    _revision = scene.revision;
  }

  List<OfficeInteractionPoint> choices(
      OfficeAgent agent, String roomId, RoutineActivity activity) {
    _prepare();
    final preferred = _workstations[agent.profile.id];
    final result = _points
        .where((p) =>
            p.roomId == roomId &&
            p.activities.contains(activity) &&
            (reservations.ownerOf(p.id) == null ||
                reservations.ownerOf(p.id) == agent.profile.id) &&
            scene.agents.every((a) =>
                identical(a, agent) ||
                ((a.position - p.position).length > .9 &&
                    (a.destination == null ||
                        (a.destination! - p.position).length > .9))))
        .toList();
    result.sort((a, b) {
      if (a.id == preferred) return -1;
      if (b.id == preferred) return 1;
      if (a.isSeat != b.isSeat) return a.isSeat ? -1 : 1;
      return (a.position - agent.position)
          .length
          .compareTo((b.position - agent.position).length);
    });
    return result;
  }

  List<V3> validApproaches(OfficeInteractionPoint point) => point.approaches
      .where((p) =>
          navigation.isWalkable(p) &&
          navigation.segmentClear(p, point.position, ignoreFurnitureIds: {
            if (point.furnitureId != null) point.furnitureId!
          }))
      .toList();

  void clearExitedSeat(OfficeAgent agent) {
    final current = agent.interaction;
    if (current != null &&
        agent.walking &&
        (agent.position - current.position).length > 1.05) {
      reservations.release(current.id, agent.profile.id);
      agent.interaction = null;
    }
  }

  void dispose() => reservations.clear();
}
