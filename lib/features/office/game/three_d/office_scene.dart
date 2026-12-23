import 'dart:convert';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui';

import '../../../agents/domain/agent_profile.dart';
import '../../../agents/domain/agent_states.dart';
import '../../../simulation/domain/agent_routine.dart';
import 'geometry.dart';
import 'interaction_point.dart';
import '../../../social/domain/social_interaction.dart';
import '../../../social/domain/agent_relationship.dart';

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
  OfficeRoom('club', 'Club', 48, 24, 13, 18, Color(0xFF8575A6)),
];

OfficeRoom get clubRoom => officeRooms.last;

const clubDanceSpots = [
  V3(52.5, 0, 34),
  V3(54.5, 0, 35),
  V3(56.5, 0, 34),
  V3(52.5, 0, 36.5),
  V3(56.5, 0, 36.5),
  V3(54.5, 0, 37.5),
  V3(54.5, 0, 32),
];

/// La abertura y el recorrido usan el mismo portal, independiente de la cámara.
class OfficeDoor {
  OfficeDoor(this.room);
  final OfficeRoom room;
  static const width = 1.8;
  static const height = 2.65;
  double openness = 0;
  bool get onWest => room.id == 'club' || room.id == 'lounge';
  double get outwardX => onWest ? -1 : 1;
  V3 get center =>
      V3(onWest ? room.x : room.x + room.width, 0, room.z + room.depth / 2);
  V3 get hinge => center + const V3(0, 0, width / 2);
  V3 get inside => center - V3(outwardX, 0, 0);
  V3 get outside => center + V3(outwardX, 0, 0);

  bool guardsSegment(V3 from, V3 to) {
    final delta = to - from;
    final t = delta.x.abs() < 1e-9
        ? 0.0
        : ((center.x - from.x) / delta.x).clamp(0.0, 1.0);
    final nearest = from + delta * t;
    return (nearest.x - center.x).abs() < .43 &&
        (nearest.z - center.z).abs() < width / 2 + .32;
  }

  void update(double dt, Iterable<OfficeAgent> agents) {
    final nearby = agents.any((a) {
      final distance = (a.position - center).length;
      return (a.walking && distance < 2.5) || distance < .8;
    });
    openness = (openness + (nearby ? 1 : -1) * dt * 3).clamp(0.0, 1.0);
    if (openness < 1e-6) openness = 0;
    if (openness > 1 - 1e-6) openness = 1;
  }
}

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
  double heading = -.18;
  final ListQueue<V3> _route = ListQueue();
  String? destinationRoomId;
  String? destinationName;
  AgentRoutineStatus? _routine;
  OfficeInteractionPoint? interaction;
  double seatAmount = 0;
  bool waitingForTraffic = false;
  PairInteraction? socialInteraction;
  String? socialPartnerName;
  bool get hasActiveSocial => socialInteraction?.phase == PairPhase.active;
  bool get seated => !walking && interaction?.isSeat == true;
  bool get workingAtDesk =>
      seated &&
      interaction!.activities.contains(RoutineActivity.work) &&
      _routine?.phase == RoutinePhase.active &&
      _routine?.shiftState == ShiftState.onDuty &&
      _routine?.plan.activity == RoutineActivity.work;
  bool get animated => dancing || (workingAtDesk && seatAmount >= .99);
  int get poseKey => Object.hash(
      visualState, socialState, (seatAmount * 16).round(), interaction?.id);
  String? get interactionLabel => interaction?.label;
  void applyRoutine(AgentRoutineStatus status) => _routine = status;
  bool get hasRoute => _route.isNotEmpty;
  bool get walking => hasRoute || waitingForTraffic;
  V3? get destination => _route.isEmpty ? null : _route.last;
  List<V3> get remainingRoute => List.unmodifiable(_route);
  bool get inClub => clubRoom.contains(position.x, position.z, inset: .1);
  bool get dancing =>
      !walking &&
      inClub &&
      (socialInteraction != null
          ? hasActiveSocial &&
              socialInteraction!.kind == SocialInteractionKind.danceTogether
          : _routine == null
              ? profile.initialShift == ShiftState.freeDay
              : _routine!.phase == RoutinePhase.active &&
                  _routine!.plan.activity == RoutineActivity.dancing);
  VisualState get visualState => waitingForTraffic
      ? VisualState.idle
      : walking
          ? VisualState.walking
          : dancing
              ? VisualState.dancing
              : hasActiveSocial
                  ? socialInteraction!.kind ==
                          SocialInteractionKind.coffeeTogether
                      ? VisualState.drinking
                      : socialInteraction!.kind ==
                              SocialInteractionKind.restTogether
                          ? VisualState.resting
                          : VisualState.idle
                  : seated
                      ? VisualState.sitting
                      : _routine?.visualState ?? VisualState.idle;
  SocialState get socialState => walking
      ? SocialState.idle
      : dancing
          ? SocialState.dancing
          : hasActiveSocial
              ? switch (socialInteraction!.kind) {
                  SocialInteractionKind.conversation => SocialState.chatting,
                  SocialInteractionKind.coffeeTogether => SocialState.coffee,
                  SocialInteractionKind.restTogether => SocialState.resting,
                  SocialInteractionKind.danceTogether => SocialState.dancing,
                  SocialInteractionKind.celebration => SocialState.celebrating,
                  SocialInteractionKind.hug => SocialState.hugging,
                  SocialInteractionKind.kiss => SocialState.kissing,
                }
              : socialInteraction != null
                  ? SocialState.idle
                  : _routine?.socialState ?? SocialState.idle;
  String get activity => waitingForTraffic
      ? 'CEDIENDO EL PASO'
      : walking
          ? 'CAMINANDO · ${destinationName ?? ''}'
          : socialInteraction != null
              ? hasActiveSocial
                  ? '${socialInteraction!.kind.label.toUpperCase()} · ${socialPartnerName ?? ''}'
                  : 'ESPERANDO A ${socialPartnerName ?? ''}'
              : dancing
                  ? 'BAILANDO'
                  : seated
                      ? 'SENTADO · ${(_routine?.label ?? socialState.label).toUpperCase()}'
                      : (_routine?.label ?? socialState.label).toUpperCase();

  void follow(List<V3> route, OfficeRoom destinationRoom) {
    waitingForTraffic = false;
    _route
      ..clear()
      ..addAll(route.where((p) => (p - position).length > 1e-6));
    destinationRoomId = destinationRoom.id;
    destinationName = destinationRoom.name;
  }

  void stopWalking() {
    _route.clear();
    waitingForTraffic = false;
    destinationName = null;
    destinationRoomId = null;
  }

  /// Consume el tiempo por tramo, sin saltarse esquinas ni las puertas.
  bool advance(double dt, {required bool Function(V3, V3) mayAdvance}) {
    if (!walking) return false;
    var budget = dt * 3.6;
    while (budget > 1e-8 && _route.isNotEmpty) {
      final difference = _route.first - position;
      final length = difference.length;
      if (length < 1e-6) {
        _route.removeFirst();
        continue;
      }
      final step = math.min(length, budget);
      final next = position + difference * (step / length);
      if (!mayAdvance(position, next)) break;
      heading = math.atan2(difference.x, difference.z);
      position = next;
      budget -= step;
      if (step >= length - 1e-6) _route.removeFirst();
    }
    return !walking;
  }

  AgentPose poseAt(double time) {
    if (walking) {
      final stride = math.sin(time * 10 + phase);
      return AgentPose(stride.abs() * .045, stride * .035, stride * .55,
          -stride * .55, stride * .30);
    }
    return AgentPose.sample(time, phase, dancing: dancing);
  }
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
  final List<OfficeDoor> doors = [
    for (final room in officeRooms) OfficeDoor(room)
  ];
  int revision = 0;

  Furniture? get dj =>
      furniture.where((f) => f.kind == FurnitureKind.djBooth).firstOrNull;
  int get dancingCount => agents.where((a) => a.dancing).length;
  bool get clubActive => agents.any((a) => a.inClub);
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
