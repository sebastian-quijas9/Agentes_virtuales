import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_lab/features/agents/data/mock_agent_repository.dart';
import 'package:nexus_lab/features/office/game/three_d/geometry.dart';
import 'package:nexus_lab/features/office/game/three_d/office_models.dart';
import 'package:nexus_lab/features/office/game/three_d/office_navigation.dart';
import 'package:nexus_lab/features/office/game/three_d/office_scene.dart';

/// Comprueba geométricamente cada cruce del perímetro de cada habitación.
void expectDoorCrossings(List<V3> path, List<OfficeDoor> doors) {
  for (var i = 1; i < path.length; i++) {
    final a = path[i - 1], b = path[i], delta = b - a;
    for (final door in doors) {
      final room = door.room;
      if (delta.x.abs() > 1e-8) {
        for (final x in [room.x, room.x + room.width]) {
          final t = (x - a.x) / delta.x;
          if (t < -1e-8 || t > 1 + 1e-8) continue;
          final z = a.z + delta.z * t;
          if (z <= room.z || z >= room.z + room.depth) continue;
          expect((x - door.center.x).abs(), lessThan(1e-7), reason: room.name);
          expect((z - door.center.z).abs(),
              lessThanOrEqualTo(OfficeDoor.width / 2 - OfficeNavigation.radius),
              reason: 'Cruce fuera de la puerta de ${room.name}');
        }
      }
      if (delta.z.abs() > 1e-8) {
        for (final z in [room.z, room.z + room.depth]) {
          final t = (z - a.z) / delta.z;
          if (t < -1e-8 || t > 1 + 1e-8) continue;
          final x = a.x + delta.x * t;
          expect(x <= room.x || x >= room.x + room.width, isTrue,
              reason: 'Cruce por una pared sin puerta en ${room.name}');
        }
      }
    }
  }
}

void main() {
  test('Todas las áreas se conectan por puertas sin atravesar muebles', () {
    final scene = OfficeScene(MockAgentRepository.agents);
    final navigation = OfficeNavigation(scene);
    for (final from in scene.doors) {
      for (final to in scene.doors) {
        if (identical(from, to)) continue;
        final route = navigation.route(from.inside, to.inside);
        expect(route, isNotNull, reason: '${from.room.name} → ${to.room.name}');
        expectDoorCrossings(route!, scene.doors);
        for (var i = 1; i < route.length; i++) {
          expect(navigation.segmentClear(route[i - 1], route[i]), isTrue,
              reason: '${from.room.name} → ${to.room.name}');
        }
      }
    }
  });

  test('Cada agente puede salir de su área y entrar al club por sus puertas',
      () {
    final scene = OfficeScene(MockAgentRepository.agents);
    final navigation = OfficeNavigation(scene);
    for (final agent in scene.agents) {
      final route = navigation.route(agent.position, const V3(54.5, 0, 35));
      expect(route, isNotNull, reason: agent.profile.name);
      expectDoorCrossings(route!, scene.doors);
    }
  });

  test(
      'Una puerta bloqueada impide el recorrido y actualizar muebles recalcula la ruta',
      () {
    final scene = OfficeScene(MockAgentRepository.agents);
    final navigation = OfficeNavigation(scene);
    final from = scene.doors.firstWhere((d) => d.room.id == 'research');
    final to = scene.doors.firstWhere((d) => d.room.id == 'club');
    expect(navigation.route(from.inside, to.inside), isNotNull);
    final block = Furniture(
        id: 'blocked_door',
        label: 'Obstáculo',
        kind: FurnitureKind.shelf,
        x: from.center.x,
        z: from.center.z,
        width: .8,
        depth: 3,
        height: 2,
        roomId: from.room.id);
    scene.furniture.add(block);
    scene.revision++;
    expect(navigation.route(from.inside, to.inside), isNull);
    scene.furniture.remove(block);
    scene.revision++;
    expect(navigation.route(from.inside, to.inside), isNotNull);
  });

  test('Las cuatro paredes y los marcos existen permanentemente en cada área',
      () {
    final scene = OfficeScene([]);
    final mesh = OfficeModels.walls(scene.doors);
    for (final room in officeRooms) {
      for (final x in [room.x, room.x + room.width]) {
        expect(
            mesh.any((face) =>
                (face.center.x - x).abs() < .15 &&
                face.center.y > .5 &&
                face.center.z > room.z &&
                face.center.z < room.z + room.depth),
            isTrue);
      }
      for (final z in [room.z, room.z + room.depth]) {
        expect(
            mesh.any((face) =>
                (face.center.z - z).abs() < .15 &&
                face.center.y > .5 &&
                face.center.x > room.x &&
                face.center.x < room.x + room.width),
            isTrue);
      }
    }
    final door = scene.doors.first;
    final leaf = OfficeModels.doorLeaf(door);
    final closedX =
        leaf.map((f) => f.center.x).reduce((a, b) => a + b) / leaf.length;
    door.openness = 1;
    final opened = OfficeModels.doorLeaf(door);
    final openedX =
        opened.map((f) => f.center.x).reduce((a, b) => a + b) / opened.length;
    expect((closedX - openedX).abs(), greaterThan(.4));
  });
}
