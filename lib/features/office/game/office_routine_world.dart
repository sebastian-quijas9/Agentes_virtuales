import '../../simulation/domain/agent_routine.dart';
import 'three_d/geometry.dart';
import 'three_d/office_navigation.dart';
import 'three_d/office_scene.dart';
import 'three_d/interaction_point.dart';
import 'office_interactions.dart';

/// Traduce áreas lógicas a posiciones del mapa existente, sin crear rutas propias.
class OfficeRoutineWorld implements RoutineWorld {
  OfficeRoutineWorld(
      {required this.scene,
      required this.navigation,
      required this.walk,
      required this.interactions});
  final OfficeScene scene;
  final OfficeNavigation navigation;
  final bool Function(OfficeAgent, V3, OfficeRoom,
      {OfficeInteractionPoint? point}) walk;
  final OfficeInteractions interactions;

  OfficeAgent _agent(String id) =>
      scene.agents.firstWhere((a) => a.profile.id == id);
  @override
  bool isWalking(String agentId) => _agent(agentId).walking;

  @override
  String roomName(String roomId) =>
      officeRooms.firstWhere((r) => r.id == roomId).name;

  @override
  bool moveToRoom(String agentId, String roomId,
      {required bool forWork, RoutineActivity? activity}) {
    final agent = _agent(agentId);
    final room = officeRooms.where((r) => r.id == roomId).firstOrNull;
    if (room == null || agent.walking) return false;
    final action = activity ??
        (forWork
            ? RoutineActivity.work
            : roomId == 'club'
                ? RoutineActivity.dancing
                : roomId == 'cafe'
                    ? RoutineActivity.coffee
                    : RoutineActivity.resting);
    if (action != RoutineActivity.waiting) {
      for (final point in interactions.choices(agent, roomId, action)) {
        if (walk(agent, point.position, room, point: point)) return true;
      }
      return false;
    }
    final home = V3(agent.profile.tileX, 0, agent.profile.tileY);
    final anchor = forWork && room.contains(home.x, home.z)
        ? home
        : room.center + V3(0, 0, room.depth * .1);
    final candidates = roomId == 'club'
        ? [...clubDanceSpots]
        : [
            if (room.contains(anchor.x, anchor.z)) anchor,
            for (var x = room.x + 1; x < room.x + room.width - .7; x += .5)
              for (var z = room.z + 1; z < room.z + room.depth - .7; z += .5)
                V3(x, 0, z),
          ];
    candidates.sort((a, b) =>
        (a - anchor).dot(a - anchor).compareTo((b - anchor).dot(b - anchor)));
    final door = scene.doors.firstWhere((d) => d.room.id == roomId);
    final target = candidates
        .where((p) =>
            navigation.isWalkable(p) &&
            (p - door.center).length > 1.8 &&
            scene.agents.every((other) =>
                identical(agent, other) ||
                ((other.position - p).length > 1.25 &&
                    (other.destination == null ||
                        (other.destination! - p).length > 1.25))))
        .firstOrNull;
    return target != null && walk(agent, target, room);
  }
}
