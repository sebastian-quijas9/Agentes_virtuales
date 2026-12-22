import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show EdgeInsets;

import '../../agents/domain/agent_profile.dart';
import '../data/office_layout_store.dart';
import 'three_d/geometry.dart';
import 'three_d/office_renderer.dart';
import 'three_d/office_navigation.dart';
import 'three_d/office_scene.dart';

/// Flame aporta el ciclo de vida; la escena se proyecta desde geometría 3D.
class NexusOfficeGame extends FlameGame {
  NexusOfficeGame(
      {required List<AgentProfile> agents, OfficeLayoutStore? layoutStore})
      : scene = OfficeScene(agents),
        _store = layoutStore ?? PreferencesOfficeLayoutStore();

  final OfficeScene scene;
  late final OfficeNavigation navigation = OfficeNavigation(scene);
  final OrbitCamera camera3d = OrbitCamera();
  final OfficeRenderer renderer = OfficeRenderer();
  final ValueNotifier<int> changes = ValueNotifier(0);
  final OfficeLayoutStore _store;
  final List<String> _undo = [];
  Furniture? selected;
  bool saving = false, saveFailed = false, placementBlocked = false;
  String? notice;
  Size _viewport = Size.zero;
  EdgeInsets _viewPadding = EdgeInsets.zero;
  V3? _overviewTarget;
  double _overviewDistance = 37;
  double _pixelRatio = 1;
  double elapsed = 0;
  bool _cameraReady = false, _released = false;
  String? _beforeEdit;
  V3? _dragGround, _dragPosition;
  Future<void> _writes = Future.value();
  int _saveVersion = 0;
  String? _followAgentId;
  bool _atlasAtDesk = true;

  bool get canUndo => _undo.isNotEmpty;
  int get dancingCount => scene.dancingCount;
  double get currentZoom => 29 / camera3d.distance;
  void _notify() {
    if (!_released) changes.value++;
  }

  @override
  Color backgroundColor() => const Color(0xFF152732);

  @override
  Future<void> onLoad() async {
    await super.onLoad();
    try {
      final saved = await _store.read();
      if (saved != null) scene.restore(saved);
    } on Exception {
      notice = 'No se pudo recuperar la distribución guardada.';
    }
    renderer.prepare(scene);
    _notify();
  }

  @override
  void render(Canvas canvas) {
    super.render(canvas);
    if (_viewport.isEmpty) return;
    renderer.render(canvas, _viewport, camera3d, scene, elapsed,
        selected: selected,
        pixelRatio: _pixelRatio,
        movingAgentIds: scene.agents
            .where((a) => a.walking)
            .map((a) => a.profile.id)
            .toSet());
  }

  @override
  void update(double dt) {
    super.update(dt);
    elapsed += dt;
    final step = dt.clamp(0.0, .1);
    for (final door in scene.doors) {
      door.update(step, scene.agents);
    }
    var changed = false;
    for (final agent in scene.agents) {
      if (!agent.walking) continue;
      final previousRoom = navigation.roomAt(agent.position)?.id;
      final arrived = agent.advance(step,
          mayAdvance: (from, to) => scene.doors.every(
              (door) => door.openness >= .9 || !door.guardsSegment(from, to)));
      if (arrived) {
        changed = true;
        if (_followAgentId == agent.profile.id) {
          final destination = officeRooms
              .where((r) => r.id == agent.destinationRoomId)
              .firstOrNull;
          _followAgentId = null;
          if (destination != null) focusRoom(destination);
        }
        agent.destinationName = null;
        agent.destinationRoomId = null;
      } else if (previousRoom != navigation.roomAt(agent.position)?.id) {
        changed = true;
      }
      if (_followAgentId == agent.profile.id) {
        camera3d.target = agent.position + const V3(0, .65, 0);
      }
    }
    if (changed) _notify();
  }

  void updateViewport(Size viewport,
      {double pixelRatio = 1, EdgeInsets viewPadding = EdgeInsets.zero}) {
    if (viewport.isEmpty) return;
    final wasOverview = _overviewTarget != null &&
        (camera3d.target - _overviewTarget!).length < 1e-8 &&
        camera3d.yaw == 0 &&
        camera3d.pitch == .65 &&
        (camera3d.distance - _overviewDistance).abs() < 1e-8;
    final resized = viewport != _viewport || viewPadding != _viewPadding;
    _pixelRatio = pixelRatio.clamp(1, 3);
    _viewport = viewport;
    _viewPadding = viewPadding;
    if (!_cameraReady || (resized && wasOverview)) {
      _cameraReady = true;
      resetCamera();
    }
  }

  void resetCamera() {
    _followAgentId = null;
    if (_viewport.isEmpty) return;
    camera3d.yaw = 0;
    camera3d.pitch = .65;
    final available = Rect.fromLTRB(
        _viewPadding.left + 16,
        _viewPadding.top + math.min(76, _viewport.height * .18),
        _viewport.width - _viewPadding.right - 16,
        _viewport.height -
            _viewPadding.bottom -
            math.min(96, _viewport.height * .22));
    // Incluye la base y la iluminación elevada del club; deja libres los
    // controles superiores e inferiores para que no tapen la oficina.
    camera3d.fitBounds(const V3(0, -.45, 0), const V3(62, 5.5, 44), _viewport,
        available: available);
    _overviewTarget = camera3d.target;
    _overviewDistance = camera3d.distance;
    _notify();
  }

  void orbitBy(Offset delta) {
    _followAgentId = null;
    camera3d.orbit(delta);
  }

  void rotateView(double radians) {
    _followAgentId = null;
    camera3d.yaw = (camera3d.yaw + radians) % (2 * math.pi);
    _notify();
  }

  void panBetween(Offset from, Offset to) {
    _followAgentId = null;
    camera3d.pan(from, to, _viewport);
  }

  void setDistance(double distance) {
    _followAgentId = null;
    camera3d.distance = distance.clamp(OrbitCamera.minDistance,
        math.max(OrbitCamera.maxDistance, _overviewDistance * 2));
  }

  void zoomBy(double multiplier) => setDistance(camera3d.distance / multiplier);
  Offset? project(V3 point) => camera3d.frame(_viewport).project(point)?.point;

  void focusOnTile(double x, double z, {double? zoom}) {
    _followAgentId = null;
    camera3d.target = V3(x, .35, z);
    if (zoom != null) setDistance(29 / zoom);
    _notify();
  }

  void focusRoom(OfficeRoom room) {
    _followAgentId = null;
    camera3d.target = room.center + const V3(0, .5, 0);
    camera3d.pitch = room.id == 'club' ? .72 : .82;
    camera3d.distance =
        _viewport.aspectRatio < .8 ? (room.id == 'club' ? 31 : 28) : 24;
    if (room.id == 'club') camera3d.yaw = .15;
    _notify();
  }

  AgentProfile? agentAt(Offset point) {
    for (final entry in renderer.agentLabels.entries.toList().reversed) {
      if (entry.value.contains(point)) {
        return scene.agents
            .firstWhere((a) => a.profile.id == entry.key)
            .profile;
      }
    }
    final ray = camera3d.frame(_viewport).ray(point);
    OfficeAgent? found;
    var closest = double.infinity;
    for (final agent in scene.agents) {
      final distance = ray.box(agent.position + const V3(-.52, 0, -.4),
          agent.position + const V3(.52, 2.6, .5));
      if (distance != null && distance < closest) {
        closest = distance;
        found = agent;
      }
    }
    return found?.profile;
  }

  Furniture? furnitureAt(Offset point) {
    final ray = camera3d.frame(_viewport).ray(point);
    Furniture? found;
    var closest = double.infinity;
    for (final item in scene.furniture) {
      final distance = item.hit(ray);
      if (distance != null && distance < closest) {
        closest = distance;
        found = item;
      }
    }
    return found;
  }

  void selectAt(Offset point) {
    selected = furnitureAt(point);
    notice = null;
    placementBlocked = false;
    _notify();
  }

  void beginFurnitureDrag(Offset point) {
    selectAt(point);
    if (selected == null) return;
    _beforeEdit = scene.serialize();
    _dragGround = camera3d.frame(_viewport).onGround(point);
    _dragPosition = selected!.position;
  }

  void dragFurnitureTo(Offset point) {
    final ground = camera3d.frame(_viewport).onGround(point);
    if (ground == null ||
        selected == null ||
        _dragGround == null ||
        _dragPosition == null) {
      return;
    }
    final destination = _dragPosition! + ground - _dragGround!;
    final valid = scene.tryTransform(selected!, (destination.x * 4).round() / 4,
        (destination.z * 4).round() / 4, selected!.yaw);
    if (placementBlocked == valid) {
      placementBlocked = !valid;
      _notify();
    }
  }

  void endFurnitureDrag() {
    if (_beforeEdit != null) _commit(_beforeEdit!);
    _beforeEdit = null;
    _dragGround = null;
    _dragPosition = null;
    if (placementBlocked) {
      notice = 'Deja espacio entre los muebles y las paredes.';
    }
    placementBlocked = false;
    _notify();
  }

  bool rotateSelected([double radians = math.pi / 12]) {
    final item = selected;
    if (item == null) return false;
    final before = scene.serialize();
    if (!scene.tryTransform(item, item.x, item.z, item.yaw + radians)) {
      notice = 'Necesita más espacio para girar.';
      _notify();
      return false;
    }
    notice = null;
    _commit(before);
    return true;
  }

  bool nudgeSelected(Offset direction) {
    final item = selected;
    if (item == null) return false;
    final frame = camera3d.frame(_viewport);
    final right = V3(frame.right.x, 0, frame.right.z).normalized;
    final forward = V3(frame.forward.x, 0, frame.forward.z).normalized;
    final delta = right * (direction.dx * .25) - forward * (direction.dy * .25);
    final before = scene.serialize();
    if (!scene.tryTransform(
        item, item.x + delta.x, item.z + delta.z, item.yaw)) {
      notice = 'Ese espacio está ocupado.';
      _notify();
      return false;
    }
    notice = null;
    _commit(before);
    return true;
  }

  void _commit(String before) {
    if (before == scene.serialize()) return;
    _undo.add(before);
    if (_undo.length > 30) _undo.removeAt(0);
    unawaited(persistLayout());
    _notify();
  }

  void undoLayout() {
    if (_undo.isEmpty) return;
    scene.restore(_undo.removeLast());
    notice = null;
    unawaited(persistLayout());
    _notify();
  }

  void restoreDefaultLayout() {
    final before = scene.serialize();
    scene.restore(
        OfficeScene(scene.agents.map((a) => a.profile).toList()).serialize());
    selected = null;
    notice = null;
    _commit(before);
    _notify();
  }

  Future<void> persistLayout() {
    final value = scene.serialize(), version = ++_saveVersion;
    saving = true;
    _notify();
    // Serializar escrituras evita que un guardado anterior pise al más reciente.
    _writes = _writes.then((_) async {
      try {
        await _store.write(value);
        if (version == _saveVersion) {
          saveFailed = false;
          saving = false;
          if (notice?.startsWith('No se guardó') ?? false) {
            notice = null;
          }
        }
      } on Exception {
        if (version == _saveVersion) {
          saveFailed = true;
          saving = false;
          notice =
              'No se guardó la distribución. Pulsa Guardar para reintentar.';
        }
      }
      _notify();
    });
    return _writes;
  }

  bool isDancing(String id) =>
      scene.agents.any((a) => a.profile.id == id && a.dancing);

  bool sendToClub(String id) {
    final agent = scene.agents.firstWhere((a) => a.profile.id == id);
    if (agent.walking || agent.dancing) return false;
    const spots = [
      V3(52.5, 0, 34),
      V3(54.5, 0, 35),
      V3(56.5, 0, 34),
      V3(52.5, 0, 36.5),
      V3(56.5, 0, 36.5),
      V3(54.5, 0, 37.5),
      V3(54.5, 0, 32)
    ];
    final target = spots.firstWhere(
        (spot) => scene.agents.every((other) =>
            identical(agent, other) ||
            ((other.position - spot).length > 1 &&
                (other.destination == null ||
                    (other.destination! - spot).length > 1))),
        orElse: () => spots.last);
    return _walkTo(agent, target, clubRoom);
  }

  bool returnFromClub(String id) {
    final agent = scene.agents.firstWhere((a) => a.profile.id == id);
    if (agent.walking) return false;
    final target = id == 'luna'
        ? const V3(53, 0, 12)
        : V3(agent.profile.tileX, 0, agent.profile.tileY);
    final room = navigation.roomAt(target);
    return room != null && _walkTo(agent, target, room);
  }

  bool _walkTo(OfficeAgent agent, V3 target, OfficeRoom destination) {
    final route = navigation.route(agent.position, target);
    if (route == null) {
      notice =
          'No hay paso libre hacia ${destination.name}. Revisa la puerta y el mobiliario.';
      _notify();
      return false;
    }
    agent.follow(route, destination);
    notice = null;
    if (agent.walking) {
      focusRoom(navigation.roomAt(agent.position) ?? destination);
      camera3d.target = agent.position + const V3(0, .65, 0);
      _followAgentId = agent.profile.id;
    } else {
      focusRoom(destination);
    }
    _notify();
    return true;
  }

  void toggleAtlasWalk() {
    final atlas =
        scene.agents.where((a) => a.profile.id == 'atlas').firstOrNull;
    if (atlas == null || atlas.walking) return;
    final target = _atlasAtDesk ? const V3(39, 0, 10) : const V3(37, 0, 9);
    if (_walkTo(
        atlas, target, officeRooms.firstWhere((r) => r.id == 'research'))) {
      _atlasAtDesk = !_atlasAtDesk;
    }
  }

  void release() {
    if (_released) return;
    pauseEngine();
    _released = true;
    renderer.dispose();
    changes.dispose();
  }
}
