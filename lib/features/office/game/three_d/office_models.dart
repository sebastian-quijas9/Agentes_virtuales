import 'dart:math' as math;
import 'dart:ui';

import '../../../agents/domain/agent_states.dart';
import 'geometry.dart';
import 'mesh.dart';
import 'office_scene.dart';

const oak = Color(0xFFD4B68D),
    ivory = Color(0xFFE5E7DA),
    metal = Color(0xFF637E7D);
const teal = Color(0xFF477C70), navy = Color(0xFF203E4A);

class OfficeModels {
  static final _danceFrames = <String, (V3, double, int, List<Mesh3?>)>{};
  static String? _djTransform;
  static List<Mesh3?> _djFrames = List.filled(48, null);

  static void prepareAnimations(OfficeScene scene) {
    for (final agent in scene.agents.where((a) => a.dancing)) {
      for (var i = 0; i < 24; i++) {
        OfficeModels.agent(agent, (i + .01) / 24);
      }
    }
    final booth = scene.dj;
    if (booth != null) {
      for (var i = 0; i < 48; i++) {
        djPerson(booth, (i + .01) / 24, active: true);
      }
    }
  }

  static void clearAnimationCache() {
    _danceFrames.clear();
    _djFrames = List.filled(48, null);
    _djTransform = null;
  }

  static Mesh3 djPerson(Furniture booth, double time, {required bool active}) {
    final key = '${booth.x}/${booth.z}/${booth.yaw}';
    if (_djTransform != key) {
      _djTransform = key;
      _djFrames = List.filled(48, null);
    }
    final frame = active ? (time * 24).floor() % 48 : 0;
    if (_djFrames[frame] != null) return _djFrames[frame]!;
    final sample = frame / 24;
    final person = _person(
        const Color(0xFF494365),
        const Color(0xFFC99D7C),
        const Color(0xFF26303F),
        AgentPose(math.sin(sample * math.pi * 4) * .035, 0, 0, 0, 0),
        dj: true,
        time: sample);
    final local = MeshBuilder()..add(person, const V3(0, 0, -1.35));
    final world = MeshBuilder()..add(local.faces, booth.position, booth.yaw);
    return _djFrames[frame] = world.faces;
  }

  static Mesh3 floor() {
    final m = MeshBuilder()..layer = -4;
    m.box(const V3(31, -.24, 22), 62, .4, 44, const Color(0xFF6C8585));
    m.layer = -3;
    for (var x = 0; x < 62; x += 2) {
      for (var z = 0; z < 44; z += 2) {
        m.plane(
            x + .015,
            z + .015,
            1.97,
            1.97,
            (x + z) % 4 == 0
                ? const Color(0xFFCFD5C8)
                : const Color(0xFFD6DCD0));
      }
    }
    m.layer = -2;
    for (final room in officeRooms) {
      final wood = ['direction', 'meeting', 'cafe', 'lounge'].contains(room.id);
      for (var x = 0.0; x < room.width; x += 2) {
        for (var z = 0.0; z < room.depth; z += (wood ? .55 : 2)) {
          final base = room.id == 'club'
              ? const Color(0xFF273147)
              : wood
                  ? oak
                  : room.accent;
          m.plane(
              room.x + x,
              room.z + z,
              math.min(1.98, room.width - x),
              math.min(wood ? .53 : 1.98, room.depth - z),
              tint(base, ((x + z * 3).floor() % 3) * .025 + .96),
              y: .035);
        }
      }
      if (room.id != 'club' && room.id != 'cafe') {
        m.layer = -1;
        m.plane(room.x + 2, room.z + 3.1, room.width - 3.4, room.depth - 4.3,
            tint(room.accent, .85),
            y: .05);
        m.layer = -2;
      }
    }
    return m.faces;
  }

  static Mesh3 walls(Iterable<OfficeDoor> doors) {
    final m = MeshBuilder();
    for (final door in doors) {
      final room = door.room;
      final club = room.id == 'club';
      final paint = club ? const Color(0xFF34324D) : const Color(0xFFA4B5A8);
      void sideX(double x, double start, double end, {required bool glass}) {
        for (var z = start; z < end - .001; z += 2) {
          final length = math.min(2.0, end - z);
          if (glass) {
            m.box(V3(x, .22, z + length / 2), .14, .44, length, paint);
            m.box(V3(x, 1.68, z + length / 2), .055, 2.40, length - .05,
                club ? const Color(0x775F719E) : const Color(0x779BC9CF));
            m.box(V3(x, 1.65, z), .14, 2.7, .05, metal);
          } else {
            m.box(V3(x, 1.5, z + length / 2), .14, 3.0, length, paint);
          }
          m.box(V3(x, 2.97, z + length / 2), .17, .06, length,
              club ? const Color(0xFFB188E4) : const Color(0xFFF3E9CA),
              glow: true);
        }
      }

      for (final x in [room.x, room.x + room.width]) {
        final glass = x > room.x;
        if ((x - door.center.x).abs() < .01) {
          sideX(x, room.z, door.center.z - OfficeDoor.width / 2, glass: glass);
          sideX(x, door.center.z + OfficeDoor.width / 2, room.z + room.depth,
              glass: glass);
          m.box(V3(x, (OfficeDoor.height + 3) / 2, door.center.z), .14,
              3 - OfficeDoor.height, OfficeDoor.width, paint);
        } else {
          sideX(x, room.z, room.z + room.depth, glass: glass);
        }
      }
      for (final z in [room.z, room.z + room.depth]) {
        for (var x = room.x; x < room.x + room.width - .001; x += 2) {
          final length = math.min(2.0, room.x + room.width - x);
          final center = x + length / 2;
          if (club && z == room.z) {
            m.box(V3(center, 1.5, z), length, 3, .14, paint);
          } else {
            m.box(V3(center, .22, z), length, .44, .14, paint);
            m.box(V3(center, 1.68, z), length - .05, 2.40, .055,
                club ? const Color(0x775F719E) : const Color(0x779BC9CF));
            m.box(V3(x, 1.65, z), .05, 2.7, .14, metal);
          }
          m.box(V3(center, 2.97, z), length, .06, .17, ivory);
        }
      }
      for (var i = 0; i < 10; i++) {
        m.box(V3(room.x + .09, 1.46, room.z + .35 + i * .24), .08, 2.85, .075,
            oak);
      }
      // Marcos y dintel permanentes; el hueco se comparte con navegación.
      for (final sign in [-1.0, 1.0]) {
        m.box(
            door.center +
                V3(0, OfficeDoor.height / 2,
                    sign * (OfficeDoor.width / 2 + .07)),
            .22,
            OfficeDoor.height,
            .14,
            metal);
      }
      m.box(door.center + const V3(0, OfficeDoor.height + .07, 0), .22, .14,
          OfficeDoor.width + .28, metal);
      m.layer = -1;
      m.box(door.center + const V3(0, .07, 0), 1.0, .025,
          OfficeDoor.width + .18, const Color(0xFFABC8B5));
      m.layer = 0;
    }
    return m.faces;
  }

  static Mesh3 doorLeaf(OfficeDoor door) {
    final local = MeshBuilder();
    const width = OfficeDoor.width - .12;
    const height = OfficeDoor.height - .10;
    local.box(const V3(0, height / 2 + .04, -OfficeDoor.width / 2), .055,
        height, width, const Color(0x888FC4CB));
    for (final z in [-.07, -OfficeDoor.width + .07]) {
      local.box(V3(0, height / 2 + .04, z), .08, height, .055, metal);
    }
    for (final y in [.06, height + .02]) {
      local.box(V3(0, y, -OfficeDoor.width / 2), .08, .06, width, metal);
    }
    for (final x in [-.09, .09]) {
      local.rod(V3(x, 1.03, -OfficeDoor.width + .25),
          V3(x, 1.36, -OfficeDoor.width + .25), .025, ivory,
          sides: 6);
    }
    final world = MeshBuilder()
      ..add(
          local.faces, door.hinge, door.outwardX * door.openness * math.pi / 2);
    return world.faces;
  }

  static Mesh3 furniture(Furniture item) {
    final m = MeshBuilder();
    switch (item.kind) {
      case FurnitureKind.desk:
        _desk(m, item);
      case FurnitureKind.chair:
        _chair(m);
      case FurnitureKind.shelf:
        _shelf(m);
      case FurnitureKind.sofa:
        _sofa(m, item.roomId == 'club' ? const Color(0xFF9B82B5) : teal);
      case FurnitureKind.plant:
        _plant(m, item.height);
      case FurnitureKind.table:
        _table(m, item);
      case FurnitureKind.bar:
        _bar(m, item);
      case FurnitureKind.djBooth:
        _djBooth(m);
      case FurnitureKind.speaker:
        _speaker(m);
      case FurnitureKind.server:
        _server(m);
    }
    final result = MeshBuilder()..add(m.faces, item.position, item.yaw);
    result.layer = -1;
    // Sombras de contacto suaves, en anillos transparentes sobre el suelo.
    for (var i = 3; i >= 0; i--) {
      result.disc(
          item.position + V3(.13, .065 + (3 - i) * .001, .12),
          item.width * (.46 + i * .06),
          item.depth * (.40 + i * .07),
          Color.from(
              alpha: .025 + (3 - i) * .012, red: .08, green: .14, blue: .15));
    }
    return result.faces;
  }

  static void _desk(MeshBuilder m, Furniture item) {
    for (final x in [-1.46, 1.46]) {
      for (final z in [-.6, .6]) {
        m.box(V3(x, .46, z), .09, .88, .09, metal);
      }
    }
    m.roundedBox(const V3(0, .94, 0), 3.3, .12, 1.6, oak, bevel: .10);
    m.box(const V3(1.15, .45, .15), .65, .75, 1.05, ivory);
    for (final y in [.3, .54]) {
      m.box(V3(1.15, y, .68), .46, .02, .015, metal);
    }
    m.roundedBox(
        const V3(-.15, 1.009, .13), 1.9, .015, .87, const Color(0xFF536C6C));
    final design = item.roomId == 'design' || item.roomId == 'writing';
    for (final x in [-.72, .55]) {
      m.box(V3(x, 1.20, -.42), .055, .4, .06, metal);
      m.box(V3(x, 1.02, -.42), .44, .04, .32, metal);
      m.roundedBox(V3(x, 1.57, -.43), 1.12, .67, .08, navy, bevel: .04);
      m.box(V3(x, 1.57, -.382), 1.01, .56, .014,
          design ? const Color(0xFFE1D5BD) : const Color(0xFF123E48),
          glow: true);
      if (design) {
        m.box(V3(x - .22, 1.59, -.37), .42, .39, .01, const Color(0xFF94BAAB),
            glow: true);
        m.box(V3(x + .25, 1.65, -.37), .33, .19, .01, const Color(0xFFC59C88),
            glow: true);
      } else {
        for (var i = 0; i < 5; i++) {
          m.box(
              V3(x - .06 + (i % 2) * .08, 1.76 - i * .08, -.37),
              .42 + (i % 3) * .12,
              .017,
              .01,
              i.isEven ? const Color(0xFF9AD6B8) : const Color(0xFFC7B48D),
              glow: true);
        }
      }
    }
    m.roundedBox(const V3(-.2, 1.04, .4), .85, .045, .29, ivory, bevel: .035);
    m.sphere(const V3(.51, 1.045, .4), const V3(.08, .04, .12), ivory,
        segments: 6, rings: 3);
    m.cylinder(const V3(1.36, 1.13, .4), .09, .24, ivory);
    m.box(const V3(-1.35, 1.025, .35), .35, .04, .45, const Color(0xFFC48E76));
  }

  static void _chair(MeshBuilder m) {
    m.cylinder(const V3(0, .35, 0), .05, .6, metal, sides: 7);
    for (var i = 0; i < 5; i++) {
      final p = V3(math.cos(i * math.pi * .4) * .42, .12,
          math.sin(i * math.pi * .4) * .42);
      m.rod(const V3(0, .16, 0), p, .035, metal, sides: 5);
      m.sphere(p - const V3(0, .04, 0), const V3(.065, .065, .06), navy,
          segments: 5, rings: 3);
    }
    m.roundedBox(const V3(0, .67, 0), .83, .15, .78, teal);
    m.roundedBox(const V3(0, 1.08, .32), .82, .69, .14, tint(teal, .9));
    for (final x in [-.49, .49]) {
      m.rod(V3(x, .68, 0), V3(x, .91, .12), .035, metal, sides: 5);
      m.roundedBox(V3(x, .92, -.02), .12, .08, .45, metal, bevel: .04);
    }
  }

  static void _shelf(MeshBuilder m) {
    m.box(const V3(0, .9, -.27), 3.7, 1.8, .08, const Color(0xFF897E64));
    for (final x in [-1.8, 1.8]) {
      m.box(V3(x, .94, 0), .1, 1.87, .65, oak);
    }
    for (final y in [.08, .65, 1.23, 1.84]) {
      m.box(V3(0, y, 0), 3.7, .09, .65, oak);
    }
    const colors = [
      Color(0xFF739D8A),
      Color(0xFFE0CCAA),
      Color(0xFFAA8070),
      Color(0xFF8EA6B3)
    ];
    for (var row = 0; row < 3; row++) {
      for (var i = 0; i < 14; i++) {
        m.box(V3(-1.56 + i * .23, .30 + row * .59, .02), .14,
            .32 + (i % 3) * .055, .38, colors[(i + row) % 4]);
      }
    }
  }

  static void _sofa(MeshBuilder m, Color color) {
    for (final x in [-1.55, 1.55]) {
      for (final z in [-.53, .53]) {
        m.cylinder(V3(x, .13, z), .055, .25, metal, sides: 6);
      }
    }
    m.roundedBox(const V3(0, .38, 0), 3.7, .42, 1.5, color);
    m.roundedBox(const V3(0, .94, -.61), 3.7, .86, .32, tint(color, .92));
    for (final x in [-1.02, 0.0, 1.02]) {
      m.roundedBox(V3(x, .66, .05), .97, .22, 1.06, tint(color, 1.09));
    }
    for (final x in [-1.7, 1.7]) {
      m.roundedBox(V3(x, .77, 0), .3, .62, 1.45, color);
    }
    m.roundedBox(
        const V3(-1.12, .98, -.3), .48, .48, .20, const Color(0xFFD8BC97));
  }

  static void _plant(MeshBuilder m, double height) {
    m.cylinder(const V3(0, .29, 0), .34, .56, const Color(0xFFDCDCCB));
    m.disc(const V3(0, .58, 0), .28, .28, const Color(0xFF514C3C));
    for (var i = 0; i < 7; i++) {
      final angle = i * 2.4;
      final p = V3(math.cos(angle) * .52, height - .5 + (i % 3) * .16,
          math.sin(angle) * .52);
      m.rod(const V3(0, .53, 0), p, .018, const Color(0xFF4A7955), sides: 4);
      final tip = p + const V3(0, .4, 0), bottom = p - const V3(0, .36, 0);
      final a =
          p + V3(math.cos(angle + 1.57) * .24, 0, math.sin(angle + 1.57) * .24);
      final b =
          p - V3(math.cos(angle + 1.57) * .24, 0, math.sin(angle + 1.57) * .24);
      final ridge = p + V3(math.cos(angle) * .11, .04, math.sin(angle) * .11);
      final color = [
        const Color(0xFF558768),
        const Color(0xFF79A179),
        const Color(0xFF397B5B)
      ][i % 3];
      m.polygon([bottom, a, tip, ridge], color, doubleSided: true);
      m.polygon([bottom, ridge, tip, b], tint(color, 1.12), doubleSided: true);
    }
  }

  static void _table(MeshBuilder m, Furniture item) {
    if (item.width > 4) {
      for (final x in [-2.1, 2.1]) {
        m.box(V3(x, .42, 0), .3, .84, 1.5, teal);
      }
      m.roundedBox(const V3(0, .91, 0), item.width, .12, item.depth, oak,
          bevel: .3);
      m.box(const V3(0, .983, 0), 1.3, .025, .38, metal);
      for (final x in [-1.7, 1.7]) {
        m.box(V3(x, .99, .4), .65, .018, .45, ivory);
      }
    } else {
      m.cylinder(V3(0, item.height / 2, 0), .18, item.height - .08, metal);
      m.cylinder(V3(0, item.height - .04, 0), item.width / 2, .1, oak,
          sides: 16);
      m.cylinder(V3(.25, item.height + .1, .15), .075, .17, ivory, sides: 8);
    }
  }

  static void _bar(MeshBuilder m, Furniture item) {
    m.box(const V3(0, .6, 0), item.width, 1.2, item.depth, oak);
    m.box(const V3(0, 1.25, 0), item.width + .13, .13, item.depth + .13, ivory);
    m.roundedBox(const V3(-1.3, 1.55, -.14), 1.0, .6, .65, metal, bevel: .06);
    m.box(const V3(-1.3, 1.57, .195), .7, .35, .02, navy);
    m.box(const V3(-1.3, 1.67, .215), .25, .08, .02, const Color(0xFF9BCBB6),
        glow: true);
    for (var i = 0; i < 3; i++) {
      m.cylinder(V3(.9 + i * .33, 1.39, .2), .09, .21, ivory);
    }
  }

  static void _djBooth(MeshBuilder m) {
    m.box(const V3(0, .62, 0), 5.4, 1.24, 1.6, const Color(0xFF25253D));
    m.roundedBox(
        const V3(0, 1.28, 0), 5.55, .13, 1.74, const Color(0xFF45415A));
    m.box(const V3(0, .65, .817), 4.9, .73, .025, const Color(0xFF513C80));
    m.box(const V3(0, .25, .835), 5.05, .04, .015, const Color(0xFFB88DFA),
        glow: true);
    for (final x in [-1.65, 1.65]) {
      m.roundedBox(V3(x, 1.40, 0), 1.25, .13, 1.23, navy, bevel: .08);
      m.cylinder(V3(x, 1.49, .05), .40, .045, const Color(0xFF70829C),
          sides: 18);
      m.cylinder(V3(x, 1.52, .05), .25, .025, const Color(0xFF1B2540),
          sides: 14);
      m.box(V3(x + .38, 1.52, -.36), .24, .03, .22, const Color(0xFF72D3D9),
          glow: true);
    }
    m.box(const V3(0, 1.42, 0), 1.18, .18, 1.2, const Color(0xFF172A3A));
    for (var row = 0; row < 4; row++) {
      for (var col = 0; col < 4; col++) {
        m.box(
            V3(-.36 + col * .24, 1.525, -.4 + row * .24),
            .13,
            .02,
            .13,
            (row + col).isEven
                ? const Color(0xFFB497EF)
                : const Color(0xFF78D6CE),
            glow: true);
      }
    }
  }

  static void _speaker(MeshBuilder m) {
    m.box(const V3(0, 1.26, 0), .9, 2.52, 1, navy);
    for (final y in [.6, 1.6]) {
      m.sphere(V3(0, y, .51), const V3(.31, .31, .04), const Color(0xFF111E32),
          rings: 4, segments: 12);
      m.sphere(V3(0, y, .56), const V3(.14, .14, .025), const Color(0xFF687795),
          rings: 4, segments: 10);
    }
    m.box(const V3(0, 2.2, .515), .55, .035, .02, const Color(0xFFB9A0E8),
        glow: true);
  }

  static void _server(MeshBuilder m) {
    m.box(const V3(0, 1.05, 0), .85, 2.1, .85, navy);
    for (var i = 0; i < 7; i++) {
      m.box(V3(0, .25 + i * .25, .434), .67, .16, .02, const Color(0xFF142C37));
      m.box(
          V3(-.23, .25 + i * .25, .45), .045, .04, .02, const Color(0xFF8DD6A7),
          glow: true);
    }
  }

  static Mesh3 agent(OfficeAgent agent, double time) {
    final frame = (time * 24).floor() % 24;
    List<Mesh3?>? frames;
    if (agent.animated) {
      var cached = _danceFrames[agent.profile.id];
      if (cached == null ||
          cached.$1.x != agent.position.x ||
          cached.$1.z != agent.position.z ||
          cached.$2 != agent.heading ||
          cached.$3 != agent.poseKey) {
        cached = (
          agent.position,
          agent.heading,
          agent.poseKey,
          List<Mesh3?>.filled(24, null)
        );
        _danceFrames[agent.profile.id] = cached;
      }
      frames = cached.$4;
      if (frames[frame] != null) return frames[frame]!;
    }
    final colors = switch (agent.profile.id) {
      'nova' => (
          const Color(0xFFAC96BC),
          const Color(0xFFE4B38E),
          const Color(0xFF513849)
        ),
      'byte' => (
          const Color(0xFF729DBB),
          const Color(0xFFBF8C67),
          const Color(0xFF2A3343)
        ),
      'echo' => (
          const Color(0xFFD4B77B),
          const Color(0xFFD5A47D),
          const Color(0xFF50423D)
        ),
      'vision' => (
          const Color(0xFFC78C82),
          const Color(0xFFDCAB83),
          const Color(0xFF795647)
        ),
      'ops' => (
          const Color(0xFF86AFA2),
          const Color(0xFFA77753),
          const Color(0xFF243C3B)
        ),
      'luna' => (
          const Color(0xFFB29AC7),
          const Color(0xFFE5B391),
          const Color(0xFF78516C)
        ),
      _ => (
          const Color(0xFF67A68A),
          const Color(0xFFB78361),
          const Color(0xFF2C3D3F)
        ),
    };
    final pose = agent.poseAt(agent.dancing ? frame / 24 : time);
    final body = _person(colors.$1, colors.$2, colors.$3, pose,
        walking: agent.walking,
        working:
            agent.workingAtDesk || agent.visualState == VisualState.working,
        coffee: agent.socialState == SocialState.coffee,
        seated: (agent.seatAmount * 16).round() / 16,
        seatHeight: agent.interaction?.seatHeight ?? .745,
        time: agent.animated ? frame / 24 : time,
        headphones: agent.profile.id == 'byte',
        glasses: ['atlas', 'echo'].contains(agent.profile.id));
    final result = MeshBuilder()
      ..add(body, agent.position, agent.heading + pose.hip);
    result.layer = -1;
    result.disc(agent.position + const V3(0, .075, 0), .46, .35,
        const Color(0x3321323B));
    if (frames != null) frames[frame] = result.faces;
    return result.faces;
  }

  static Mesh3 _person(Color shirt, Color skin, Color hair, AgentPose pose,
      {bool headphones = false,
      bool glasses = false,
      bool walking = false,
      bool working = false,
      bool coffee = false,
      double seated = 0,
      double seatHeight = .745,
      bool dj = false,
      double time = 0}) {
    final m = MeshBuilder();
    final lift = V3(
        0, pose.bounce * (1 - seated) - (.99 - seatHeight - .03) * seated, 0);
    V3 blend(V3 a, V3 b) => a * (1 - seated) + b * seated;
    for (final side in [-1.0, 1.0]) {
      final foot = blend(
          V3(side * .19, .13 + math.max(0, pose.step * side) * .4,
              pose.step * side),
          V3(side * .19, .13, .53));
      final knee = blend(
          V3(side * .19, .56 + pose.bounce * .35, .10 + pose.step.abs() * .4),
          V3(side * .19, seatHeight - .02, .50));
      final hip = V3(side * .17, .99, 0) + lift;
      m.roundedBox(foot + const V3(0, 0, .08), .24, .17, .43, ivory,
          bevel: .075);
      m.rod(foot + const V3(0, .06, -.03), knee, .11, const Color(0xFF344C5B));
      m.rod(knee, hip, .12, const Color(0xFF3D5664));
    }
    m.roundedBox(const V3(0, 1.31, 0) + lift, .64, .68, .42, shirt, bevel: .14);
    m.cylinder(const V3(0, 1.73, 0) + lift, .13, .22, skin);
    m.sphere(const V3(0, 2.02, 0) + lift, const V3(.32, .36, .29), skin,
        segments: 12, rings: 7);
    m.sphere(const V3(0, 2.08, -.025) + lift, const V3(.335, .34, .30), hair,
        segments: 12, rings: 4, end: math.pi / 2);
    m.roundedBox(const V3(0, 2.19, .20) + lift, .54, .12, .13, hair,
        bevel: .05);
    for (final side in [-1.0, 1.0]) {
      m.sphere(V3(side * .31, 2.0, 0) + lift, const V3(.065, .1, .085), skin,
          segments: 6, rings: 4);
      m.sphere(
          V3(side * .117, 2.047, .272) + lift, const V3(.026, .039, .018), navy,
          segments: 6, rings: 4);
      m.box(V3(side * .117, 2.13, .266) + lift, .075, .018, .015, hair);
    }
    m.sphere(const V3(0, 1.99, .287) + lift, const V3(.045, .057, .06),
        tint(skin, .98),
        segments: 6, rings: 4);
    m.box(const V3(0, 1.90, .268) + lift, .09, .018, .02,
        const Color(0xFFA27161));
    m.box(const V3(0, 1.59, .219) + lift, .10, .09, .018, ivory);
    m.rod(const V3(-.05, 1.57, .225) + lift, const V3(-.11, 1.24, .228) + lift,
        .011, metal,
        sides: 4);
    m.rod(const V3(.05, 1.57, .225) + lift, const V3(.01, 1.24, .228) + lift,
        .011, metal,
        sides: 4);
    m.roundedBox(const V3(-.045, 1.23, .238) + lift, .17, .13, .025, ivory,
        bevel: .02);
    for (final side in [-1.0, 1.0]) {
      final angle = side < 0 ? pose.leftArm : pose.rightArm;
      final shoulder = V3(side * .32, 1.56, 0) + lift;
      var elbow = shoulder +
          V3(side * (walking ? 0 : .22), -math.cos(angle) * .4,
              math.sin(angle) * (walking ? .12 : .16));
      var hand = elbow +
          V3(side * (walking ? 0 : .07), -math.cos(angle + .35) * .37,
              (walking ? .06 : .10) + math.sin(angle) * (walking ? .12 : .15));
      if (working) {
        elbow = V3(side * .37, 1.20 + seated * .04, .16 + seated * .15) + lift;
        hand = V3(
                side * .23,
                1.16 +
                    seated * .1 +
                    math.sin(time * math.pi * 6 + side) * .014 * seated,
                .47 + seated * .40) +
            lift;
      }
      if (coffee && side > 0) {
        elbow = const V3(.48, 1.23, .13) + lift;
        hand = const V3(.32, 1.50, .34) + lift;
        m.cylinder(const V3(.32, 1.59, .34) + lift, .085, .18, ivory);
        m.disc(const V3(.32, 1.687, .34) + lift, .065, .065,
            const Color(0xFF604735),
            sides: 8);
      }
      if (dj) {
        elbow = V3(side * .50, 1.38, .35);
        hand = side < 0
            ? V3(-.6 + math.sin(time * math.pi) * .2, 1.45, .70)
            : V3(.48, 1.65 + math.sin(time * math.pi) * .35, .28);
      }
      m.rod(shoulder, elbow, .115, shirt);
      m.sphere(elbow, const V3(.11, .11, .11), shirt, segments: 6, rings: 3);
      m.rod(elbow, hand, .085, skin);
      m.sphere(hand, const V3(.10, .11, .09), skin, segments: 7, rings: 4);
    }
    if (headphones || dj) {
      for (final side in [-1.0, 1.0]) {
        m.roundedBox(V3(side * .35, 2.04, 0) + lift, .12, .24, .23, navy,
            bevel: .05);
        m.rod(V3(side * .34, 2.08, -.02) + lift,
            V3(side * .23, 2.39, -.02) + lift, .035, metal);
      }
      m.rod(const V3(-.23, 2.39, -.02) + lift, const V3(.23, 2.39, -.02) + lift,
          .035, metal);
    }
    if (glasses) {
      for (final side in [-1.0, 1.0]) {
        final x = side * .12;
        m.box(V3(x, 2.105, .297) + lift, .19, .018, .018, navy);
        m.box(V3(x, 1.99, .297) + lift, .19, .018, .018, navy);
        for (final dx in [-.088, .088]) {
          m.box(V3(x + dx, 2.05, .297) + lift, .018, .12, .018, navy);
        }
      }
      m.box(const V3(0, 2.07, .302) + lift, .06, .018, .02, navy);
    }
    return m.faces;
  }

  static Mesh3 club(OfficeScene scene, double time) {
    final m = MeshBuilder();
    final active = scene.clubActive;
    final beat = time * math.pi * 4;
    final dj = scene.dj;
    if (dj == null) return m.faces;
    const palette = [
      Color(0xFFB08CF0),
      Color(0xFF64D7D2),
      Color(0xFFE998C7),
      Color(0xFF7A99E9)
    ];
    m.layer = -1;
    for (var x = 0; x < 7; x++) {
      for (var z = 0; z < 7; z++) {
        final wave = active
            ? .45 + (math.sin(beat * .25 + x * .7 + z * .55) + 1) * .25
            : .16;
        m.plane(51 + x * 1.03, 31 + z * 1.03, .96, .96,
            tint(palette[(x + z) % palette.length], wave),
            y: .07, glow: true);
      }
    }
    m.layer = 0;
    // Pantalla detrás de la cabina; su ecualizador se mueve con el DJ.
    final screen = MeshBuilder();
    screen.box(const V3(0, 2.7, -2.0), 5.6, 1.55, .14, navy);
    for (var i = 0; i < 20; i++) {
      final height =
          active ? .25 + (math.sin(time * 3 + i * .7) + 1) * .5 : .12;
      screen.box(V3(-2.4 + i * .25, 2.05 + height / 2, -1.915), .15, height,
          .025, palette[i % 4],
          glow: true);
    }
    m.add(screen.faces, dj.position, dj.yaw);
    // Estructura elevada, focos móviles, haces y puntos de luz sobre la pista.
    for (final x in [49.4, 59.7]) {
      m.rod(V3(x, 0, 29.7), V3(x, 4.65, 29.7), .055, metal, sides: 5);
    }
    m.rod(const V3(49.4, 4.65, 29.7), const V3(59.7, 4.65, 29.7), .07, metal);
    for (var i = 0; i < 4; i++) {
      final origin = V3(50.3 + i * 2.8, 4.45, 29.7);
      final target = V3(53.9 + math.sin(time * .65 + i * 1.7) * 2.3, .095,
          34.5 + math.cos(time * .55 + i * 1.3) * 2.5);
      m.box(origin, .38, .25, .36, navy);
      final direction = (target - origin).normalized;
      m.rod(origin, origin + direction * .38, .14, navy);
      if (!active) continue;
      m.sphere(origin + direction * .40, const V3(.13, .08, .13), palette[i],
          segments: 6, rings: 3, glow: true);
      for (var side = 0; side < 8; side++) {
        final a = side * math.pi / 4, b = (side + 1) * math.pi / 4;
        m.polygon([
          origin,
          target + V3(math.cos(a) * 1.6, 0, math.sin(a) * 1.6),
          target + V3(math.cos(b) * 1.6, 0, math.sin(b) * 1.6)
        ], palette[i].withValues(alpha: .035),
            emissive: true, doubleSided: true);
      }
      m.layer = -1;
      for (var ring = 2; ring >= 0; ring--) {
        m.disc(target + V3(0, ring * .002, 0), 1.4 + ring * .25,
            1.4 + ring * .25, palette[i].withValues(alpha: .05),
            glow: true);
      }
      m.layer = 0;
    }
    m.rod(const V3(54.5, 4.4, 33.7), const V3(54.5, 5.3, 33.7), .018, metal,
        sides: 4);
    final ball = MeshBuilder()
      ..sphere(V3.zero, const V3(.49, .49, .49), ivory, segments: 14, rings: 8);
    var index = 0;
    for (final face in ball.faces) {
      m.faces.add(Face3(
          [
            for (final p in face.points)
              p.rotatedY(time * .35) + const V3(54.5, 4.3, 33.7)
          ],
          active && index++ % 5 == 0
              ? palette[index % 4]
              : tint(ivory, .65 + (index % 4) * .11),
          normal: face.normal.rotatedY(time * .35),
          emissive: active && index % 5 == 0));
    }
    return m.faces;
  }
}
