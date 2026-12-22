import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';

import '../../agents/domain/agent_profile.dart';
import '../data/office_layout_store.dart';
import 'three_d/geometry.dart';
import 'three_d/office_renderer.dart';
import 'three_d/office_scene.dart';

enum OfficeInteraction { orbit, pan, furnish }

/// Flame aporta el ciclo de vida; la escena se proyecta desde geometría 3D.
class NexusOfficeGame extends FlameGame {
  NexusOfficeGame(
      {required List<AgentProfile> agents, OfficeLayoutStore? layoutStore})
      : scene = OfficeScene(agents),
        _store = layoutStore ?? PreferencesOfficeLayoutStore();

  final OfficeScene scene;
  final OrbitCamera camera3d = OrbitCamera();
  final OfficeRenderer renderer = OfficeRenderer();
  final ValueNotifier<int> changes = ValueNotifier(0);
  final OfficeLayoutStore _store;
  final List<String> _undo = [];
  OfficeInteraction interaction = OfficeInteraction.orbit;
  Furniture? selected;
  bool wallsVisible = true,
      saving = false,
      saveFailed = false,
      placementBlocked = false;
  String? notice;
  Size _viewport = Size.zero;
  double _pixelRatio = 1;
  double elapsed = 0;
  bool _cameraReady = false, _released = false;
  String? _beforeEdit;
  V3? _dragGround, _dragPosition;
  Future<void> _writes = Future.value();
  int _saveVersion = 0;
  V3? _walkFrom, _walkTo;
  double _walkElapsed = 0;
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
        wallsVisible: wallsVisible,
        pixelRatio: _pixelRatio,
        movingAgentId: _walkFrom != null ? 'atlas' : null);
  }

  @override
  void update(double dt) {
    super.update(dt);
    elapsed += dt;
    if (_walkFrom != null && _walkTo != null) {
      _walkElapsed += dt;
      final progress = (_walkElapsed / 1.8).clamp(0.0, 1.0);
      final atlas =
          scene.agents.where((a) => a.profile.id == 'atlas').firstOrNull;
      if (atlas != null) {
        atlas.position = _walkFrom! * (1 - progress) + _walkTo! * progress;
      }
      if (progress >= 1) {
        _walkFrom = null;
        _walkTo = null;
      }
    }
  }

  void updateViewport(Size viewport, {double pixelRatio = 1}) {
    if (viewport.isEmpty) return;
    _pixelRatio = pixelRatio.clamp(1, 3);
    _viewport = viewport;
    if (!_cameraReady) {
      _cameraReady = true;
      resetCamera();
    }
  }

  void resetCamera() {
    camera3d.target = const V3(25, .35, 22);
    camera3d.yaw = .78;
    camera3d.pitch = .76;
    camera3d.distance = _viewport.aspectRatio < .8 ? 32 : 37;
    _notify();
  }

  void orbitBy(Offset delta) => camera3d.orbit(delta);
  void rotateView(double radians) {
    camera3d.yaw = (camera3d.yaw + radians) % (2 * math.pi);
    _notify();
  }

  void panBetween(Offset from, Offset to) => camera3d.pan(from, to, _viewport);
  void setDistance(double distance) => camera3d.distance =
      distance.clamp(OrbitCamera.minDistance, OrbitCamera.maxDistance);
  void zoomBy(double multiplier) => setDistance(camera3d.distance / multiplier);
  void toggleWalls() {
    wallsVisible = !wallsVisible;
    _notify();
  }

  Offset? project(V3 point) => camera3d.frame(_viewport).project(point)?.point;

  void focusOnTile(double x, double z, {double? zoom}) {
    camera3d.target = V3(x, .35, z);
    if (zoom != null) setDistance(29 / zoom);
    _notify();
  }

  void focusRoom(OfficeRoom room) {
    camera3d.target = room.center + const V3(0, .5, 0);
    camera3d.pitch = room.id == 'club' ? .72 : .82;
    camera3d.distance =
        _viewport.aspectRatio < .8 ? (room.id == 'club' ? 31 : 28) : 24;
    if (room.id == 'club') camera3d.yaw = .15;
    _notify();
  }

  void setInteraction(OfficeInteraction mode) {
    endFurnitureDrag();
    interaction = mode;
    if (mode != OfficeInteraction.furnish) selected = null;
    notice = null;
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

  void sendToClub(String id) {
    final agent = scene.agents.firstWhere((a) => a.profile.id == id);
    if (id == 'atlas') {
      _walkFrom = null;
      _walkTo = null;
    }
    const spots = [
      V3(52.5, 0, 34),
      V3(54.5, 0, 35),
      V3(56.5, 0, 34),
      V3(52.5, 0, 36.5),
      V3(56.5, 0, 36.5),
      V3(54.5, 0, 37.5),
      V3(54.5, 0, 32)
    ];
    agent.position = spots.firstWhere(
        (spot) => scene.agents.every((other) =>
            identical(agent, other) || (other.position - spot).length > 1),
        orElse: () => spots.last);
    focusRoom(clubRoom);
    _notify();
  }

  void returnFromClub(String id) {
    final agent = scene.agents.firstWhere((a) => a.profile.id == id);
    agent.position = id == 'luna'
        ? const V3(53, 0, 12)
        : V3(agent.profile.tileX, 0, agent.profile.tileY);
    camera3d.target = agent.position + const V3(0, .5, 0);
    camera3d.distance = 27;
    _notify();
  }

  void toggleAtlasWalk() {
    if (_walkFrom != null) return;
    final atlas =
        scene.agents.where((a) => a.profile.id == 'atlas').firstOrNull;
    if (atlas == null) return;
    _walkFrom = atlas.position;
    _walkTo = _atlasAtDesk ? const V3(39, 0, 10) : const V3(37, 0, 9);
    _atlasAtDesk = !_atlasAtDesk;
    _walkElapsed = 0;
    focusRoom(officeRooms.firstWhere((r) => r.id == 'research'));
  }

  void release() {
    if (_released) return;
    pauseEngine();
    _released = true;
    renderer.dispose();
    changes.dispose();
  }
}
