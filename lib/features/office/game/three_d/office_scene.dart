import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import '../../../agents/domain/agent_profile.dart';
import 'geometry.dart';

class OfficeRoom {
  const OfficeRoom(
      this.id, this.name, this.x, this.z, this.width, this.depth, this.accent);
  final String id, name;
  final double x, z, width, depth;
  final Color accent;
  V3 get center => V3(x + width / 2, 0, z + depth / 2);
  bool contains(double px, double pz, {double inset = 0}) =>
      px >= x + inset &&
      px <= x + width - inset &&
      pz >= z + inset &&
      pz <= z + depth - inset;
}

const officeRooms = [
  OfficeRoom('direction', 'Dirección', 3, 3, 12, 10, Color(0xFFC6B18B)),
  OfficeRoom('meeting', 'Reuniones', 18, 3, 12, 10, Color(0xFFC9B28E)),
  OfficeRoom('research', 'Investigación', 33, 3, 12, 10, Color(0xFF91B6A3)),
  OfficeRoom('design', 'Diseño', 3, 17, 12, 10, Color(0xFFCBA38D)),
  OfficeRoom('writing', 'Redacción', 18, 17, 12, 10, Color(0xFF9BB5A3)),
  OfficeRoom('development', 'Desarrollo', 33, 17, 12, 10, Color(0xFF8EADB9)),
  OfficeRoom('qa', 'QA / Pruebas', 3, 31, 12, 10, Color(0xFFA5B7C7)),
  OfficeRoom('operations', 'Operaciones', 18, 31, 12, 10, Color(0xFF93ADA0)),
  OfficeRoom('cafe', 'Cafetería', 33, 31, 12, 10, Color(0xFFD3B994)),
  OfficeRoom('lounge', 'Lounge', 48, 5, 11, 13, Color(0xFFA0B396)),
  OfficeRoom('club', 'NEXUS Club', 48, 24, 13, 18, Color(0xFF8575A6)),
];

OfficeRoom get clubRoom => officeRooms.last;

enum FurnitureKind {
  desk,
  chair,
  shelf,
  sofa,
  plant,
  table,
  bar,
  djBooth,
  speaker,
  server
}

class Furniture {
  Furniture(
      {required this.id,
      required this.label,
      required this.kind,
      required this.x,
      required this.z,
      required this.width,
      required this.depth,
      required this.height,
      required this.roomId,
      this.yaw = 0});
  final String id, label, roomId;
  final FurnitureKind kind;
  final double width, depth, height;
  double x, z, yaw;
  V3 get position => V3(x, 0, z);
  Map<String, double> get transform => {'x': x, 'z': z, 'yaw': yaw};

  void restore(Map<String, dynamic> data) {
    final px = data['x'], pz = data['z'], angle = data['yaw'];
    if (px is! num ||
        pz is! num ||
        angle is! num ||
        !px.isFinite ||
        !pz.isFinite ||
        !angle.isFinite) {
      return;
    }
    final previous = transform;
    x = px.toDouble();
    z = pz.toDouble();
    yaw = angle.toDouble() % (2 * math.pi);
    if (!insideBuilding) {
      x = previous['x']!;
      z = previous['z']!;
      yaw = previous['yaw']!;
    }
  }

  List<V3> get corners => [
        V3(-width / 2, 0, -depth / 2),
        V3(width / 2, 0, -depth / 2),
        V3(width / 2, 0, depth / 2),
        V3(-width / 2, 0, depth / 2),
      ].map((p) => p.rotatedY(yaw) + position).toList();

  bool get insideBuilding => corners
      .every((p) => p.x >= .3 && p.x <= 61.7 && p.z >= .3 && p.z <= 43.7);

  double? hit(Ray3 ray) =>
      Ray3((ray.origin - position).rotatedY(-yaw), ray.direction.rotatedY(-yaw))
          .box(V3(-width / 2, 0, -depth / 2), V3(width / 2, height, depth / 2));

  /// Ejes separadores de las dos huellas giradas; las alfombras no colisionan.
  bool overlaps(Furniture other) {
    final delta = other.position - position;
    final axes = [
      const V3(1, 0, 0).rotatedY(yaw),
      const V3(0, 0, 1).rotatedY(yaw),
      const V3(1, 0, 0).rotatedY(other.yaw),
      const V3(0, 0, 1).rotatedY(other.yaw)
    ];
    double radius(Furniture f, V3 axis) =>
        axis.dot(const V3(1, 0, 0).rotatedY(f.yaw)).abs() * f.width / 2 +
        axis.dot(const V3(0, 0, 1).rotatedY(f.yaw)).abs() * f.depth / 2;
    return axes.every((axis) =>
        delta.dot(axis).abs() < radius(this, axis) + radius(other, axis) + .04);
  }
}

List<Furniture> defaultFurniture() {
  final result = <Furniture>[];
  for (final room in officeRooms) {
    var index = 0;
    void add(FurnitureKind kind, String label, double x, double z, double w,
        double d, double h,
        {double angle = 0}) {
      result.add(Furniture(
          id: '${room.id}_${kind.name}_${index++}',
          label: label,
          kind: kind,
          x: room.x + x,
          z: room.z + z,
          width: w,
          depth: d,
          height: h,
          roomId: room.id,
          yaw: angle));
    }

    add(FurnitureKind.plant, 'Planta', 1.3, 1.8, .85, .85, 2.8);
    add(FurnitureKind.plant, 'Planta', room.width - 1.2, room.depth - 1.1, .85,
        .85, 2.4);
    if (room.id == 'club') {
      add(FurnitureKind.djBooth, 'Cabina de DJ', 6.5, 3.5, 5.4, 1.6, 1.6);
      add(FurnitureKind.speaker, 'Altavoz izquierdo', 1.8, 4.5, .9, 1.0, 2.6);
      add(FurnitureKind.speaker, 'Altavoz derecho', 11.2, 4.5, .9, 1.0, 2.6);
      add(FurnitureKind.sofa, 'Sofá del club', 3.0, 15.7, 3.7, 1.5, 1.4);
      add(FurnitureKind.sofa, 'Sofá del club', 10.0, 15.7, 3.7, 1.5, 1.4);
      continue;
    }
    if (room.id == 'meeting') {
      add(FurnitureKind.table, 'Mesa de reuniones', 6.1, 5.3, 6.0, 2.6, .95);
      for (final xx in [3.7, 6.0, 8.3]) {
        add(FurnitureKind.chair, 'Silla de reuniones', xx, 3.2, .9, .9, 1.4,
            angle: math.pi);
        add(FurnitureKind.chair, 'Silla de reuniones', xx, 7.6, .9, .9, 1.4);
      }
    } else if (room.id == 'cafe') {
      add(FurnitureKind.bar, 'Barra de café', 6.1, 2.5, 5.4, 1.3, 1.8);
      for (final xx in [3.7, 8.4]) {
        add(FurnitureKind.table, 'Mesa de café', xx, 6.8, 1.7, 1.7, .85);
        add(FurnitureKind.chair, 'Silla de café', xx, 8.2, .85, .85, 1.35);
        add(FurnitureKind.chair, 'Silla de café', xx, 5.3, .85, .85, 1.35,
            angle: math.pi);
      }
    } else if (room.id == 'lounge' || room.id == 'direction') {
      add(FurnitureKind.sofa, 'Sofá', 3.5, 5.4, 3.7, 1.5, 1.4);
      add(FurnitureKind.table, 'Mesa auxiliar', 3.5, 7.7, 1.8, 1.3, .55);
      if (room.id == 'lounge') {
        add(FurnitureKind.sofa, 'Sofá', 7.4, 9.9, 3.7, 1.5, 1.4,
            angle: math.pi);
      } else {
        add(FurnitureKind.desk, 'Escritorio de dirección', 8.2, 5.0, 3.3, 1.6,
            1.9);
        add(FurnitureKind.chair, 'Silla de dirección', 8.2, 7.0, 1, 1, 1.5);
      }
      add(FurnitureKind.shelf, 'Librero', 7.0, 1.0, 3.7, .65, 1.9);
    } else {
      add(FurnitureKind.desk, 'Escritorio', 4.3, 4.7, 3.3, 1.6, 1.9);
      add(FurnitureKind.chair, 'Silla de trabajo', 4.0, 6.4, .9, .9, 1.4);
      add(FurnitureKind.desk, 'Escritorio', 8.8, 6.0, 3.3, 1.6, 1.9);
      add(FurnitureKind.chair, 'Silla de trabajo', 8.8, 7.8, .9, .9, 1.4);
      add(FurnitureKind.shelf, 'Librero', 8.0, 1.0, 3.7, .65, 1.9);
      if (room.id == 'operations') {
        add(FurnitureKind.server, 'Servidor', 1.1, 5.4, .85, .85, 2.1);
        add(FurnitureKind.server, 'Servidor', 1.1, 7.0, .85, .85, 2.1);
      }
    }
  }
  return result;
}

class AgentPose {
  const AgentPose(
      this.bounce, this.hip, this.leftArm, this.rightArm, this.step);
  final double bounce, hip, leftArm, rightArm, step;
  static AgentPose sample(double time, double phase, {required bool dancing}) {
    if (!dancing) {
      return AgentPose(math.sin(time * 2 + phase) * .015, 0, .08, -.08, 0);
    }
    final beat = time * math.pi * 4 + phase;
    return AgentPose(
        .08 + math.sin(beat).abs() * .15,
        math.sin(beat / 2) * .24,
        1.4 + math.sin(beat / 2) * .95,
        1.4 + math.cos(beat / 2) * .95,
        math.sin(beat) * .23);
  }
}

class OfficeAgent {
  OfficeAgent(this.profile, this.phase)
      : position = V3(profile.tileX, 0, profile.tileY);
  final AgentProfile profile;
  final double phase;
  V3 position;
  bool get dancing => clubRoom.contains(position.x, position.z, inset: .5);
  AgentPose poseAt(double time) =>
      AgentPose.sample(time, phase, dancing: dancing);
}

class OfficeScene {
  OfficeScene(List<AgentProfile> profiles)
      : furniture = defaultFurniture(),
        agents = [
          for (var i = 0; i < profiles.length; i++)
            OfficeAgent(profiles[i], i * 1.73)
        ];
  final List<Furniture> furniture;
  final List<OfficeAgent> agents;
  int revision = 0;

  Furniture? get dj =>
      furniture.where((f) => f.kind == FurnitureKind.djBooth).firstOrNull;
  int get dancingCount => agents.where((a) => a.dancing).length;
  bool get clubActive => dancingCount > 0;
  String serialize() => jsonEncode({
        'version': 1,
        'furniture': {for (final f in furniture) f.id: f.transform}
      });

  void restore(String value) {
    final data = jsonDecode(value);
    if (data is! Map || data['version'] != 1 || data['furniture'] is! Map) {
      throw const FormatException('Distribución no compatible');
    }
    for (final item in furniture) {
      final saved = data['furniture'][item.id];
      if (saved is Map<String, dynamic>) item.restore(saved);
    }
    revision++;
  }

  bool canPlace(Furniture item) {
    if (!item.insideBuilding) return false;
    final containing =
        officeRooms.where((r) => r.contains(item.x, item.z)).firstOrNull;
    if (containing != null &&
        !item.corners.every((p) => containing.contains(p.x, p.z, inset: .18))) {
      return false;
    }
    if (containing == null &&
        item.corners.any((p) => officeRooms.any((r) => r.contains(p.x, p.z)))) {
      return false;
    }
    return !furniture
        .any((other) => !identical(item, other) && item.overlaps(other));
  }

  bool tryTransform(Furniture item, double x, double z, double yaw) {
    if (!x.isFinite || !z.isFinite || !yaw.isFinite) return false;
    final previous = item.transform;
    item.x = x;
    item.z = z;
    item.yaw = yaw % (math.pi * 2);
    if (!canPlace(item)) {
      item.restore(previous);
      return false;
    }
    if (item.x != previous['x'] ||
        item.z != previous['z'] ||
        item.yaw != previous['yaw']) {
      revision++;
    }
    return true;
  }
}
