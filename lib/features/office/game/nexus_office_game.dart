import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show EdgeInsets;

import '../../agents/domain/agent_profile.dart';
import '../../agents/domain/agent_states.dart';
import '../../simulation/application/office_simulation_controller.dart';
import '../../simulation/domain/agent_routine.dart';
import '../../tasks/data/mock_agent_task_repository.dart';
import '../../tasks/domain/agent_task.dart';
import '../../social/data/mock_relationship_repository.dart';
import '../../social/domain/agent_relationship.dart';
import '../../social/domain/social_interaction.dart';
import '../data/office_layout_store.dart';
import 'office_routine_world.dart';
import 'office_interactions.dart';
import 'office_movement_controller.dart';
import 'office_social_world.dart';
import 'three_d/interaction_point.dart';
import 'three_d/geometry.dart';
import 'three_d/office_renderer.dart';
import 'three_d/office_navigation.dart';
import 'three_d/office_scene.dart';

/// Flame aporta el ciclo de vida; la escena se proyecta desde geometría 3D.
class NexusOfficeGame extends FlameGame {
  NexusOfficeGame(
      {required List<AgentProfile> agents,
      OfficeLayoutStore? layoutStore,
      AgentTaskRepository? taskRepository,
      AgentRelationshipRepository? relationshipRepository,
      this.socialSeed = 8008,
      this.socialConfig = const SocialConfig(),
      this.enableSocialSimulation = true,
      this.autoStartSimulation = true})
      : scene = OfficeScene(agents),
        _store = layoutStore ?? PreferencesOfficeLayoutStore(),
        _taskRepository = taskRepository ?? const MockAgentTaskRepository(),
        _relationshipRepository =
            relationshipRepository ?? const MockRelationshipRepository();

  final OfficeScene scene;
  late final OfficeNavigation navigation = OfficeNavigation(scene);
  late final OfficeInteractions interactions =
      OfficeInteractions(scene, navigation);
  late final OfficeMovementController movement =
      OfficeMovementController(scene, navigation, interactions);
  late final OfficeRoutineWorld routineWorld = OfficeRoutineWorld(
      scene: scene,
      navigation: navigation,
      interactions: interactions,
      walk: (agent, target, room, {point}) => _walkTo(agent, target, room,
          point: point, followCamera: false, showNotice: false));
  late final OfficeSimulationController simulation = OfficeSimulationController(
      agents: scene.agents.map((a) => a.profile),
      world: routineWorld,
      socialWorld: enableSocialSimulation
          ? OfficeSocialWorld(
              scene: scene,
              navigation: navigation,
              interactions: interactions,
              movement: movement,
              routines: () => simulation.routines)
          : null,
      socialRandom: SeededSocialRandom(socialSeed),
      socialConfig: socialConfig);
  final AgentRelationshipRepository _relationshipRepository;
  final int socialSeed;
  final SocialConfig socialConfig;
  final bool enableSocialSimulation;
  final AgentTaskRepository _taskRepository;
  final bool autoStartSimulation;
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
    if (_released) return;
    try {
      final tasks = await _taskRepository.getTasks();
      if (_released) return;
      final ids = scene.agents.map((a) => a.profile.id).toSet();
      simulation.loadTasks(tasks.where((t) => ids.contains(t.assignedAgentId)));
    } on Exception {
      if (_released) return;
      simulation.loadTasks([]);
      notice =
          'No se pudieron cargar las tareas Mock. La oficina sigue disponible.';
    }
    try {
      final relationships = await _relationshipRepository.getRelationships();
      if (_released) return;
      simulation.social?.loadRelationships(relationships);
    } on Exception {
      if (_released) return;
      notice =
          'No se pudieron cargar las relaciones Mock. Los vínculos nuevos siguen disponibles.';
    }
    _syncRoutines();
    renderer.prepare(scene);
    if (autoStartSimulation) simulation.start();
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
    if (_released || !dt.isFinite || dt < 0) return;
    super.update(dt);
    elapsed += dt;
    final step = dt.clamp(0.0, .1);
    var changed = simulation.update(step);
    for (final door in scene.doors) {
      door.update(step, scene.agents);
    }
    final previousRooms = {
      for (final a in scene.agents)
        a.profile.id: navigation.roomAt(a.position)?.id
    };
    final arrivals = movement.update(step);
    for (final agent in scene.agents) {
      if (arrivals.contains(agent.profile.id)) {
        changed = true;
        simulation.routines.arrived(agent.profile.id, simulation.clock.now);
        if (_followAgentId == agent.profile.id) {
          final destination = officeRooms
              .where((r) => r.id == agent.destinationRoomId)
              .firstOrNull;
          _followAgentId = null;
          if (destination != null) focusRoom(destination);
        }
        agent.destinationName = null;
        agent.destinationRoomId = null;
      } else if (previousRooms[agent.profile.id] !=
          navigation.roomAt(agent.position)?.id) {
        changed = true;
      }
      if (_followAgentId == agent.profile.id) {
        camera3d.target = agent.position + const V3(0, .65, 0);
      }
    }
    if (changed) {
      _syncRoutines();
      _notify();
    }
  }

  void _syncRoutines() {
    for (final agent in scene.agents) {
      agent.applyRoutine(simulation.routines.statusFor(agent.profile.id));
      agent.socialInteraction =
          simulation.social?.coordinator.forAgent(agent.profile.id);
      agent.socialPartnerName = agent.socialInteraction == null
          ? null
          : scene.agents
              .firstWhere((a) =>
                  a.profile.id ==
                  agent.socialInteraction!.partnerOf(agent.profile.id))
              .profile
              .name;
      if (!agent.walking &&
          agent.visualState == VisualState.working &&
          agent.interaction == null) {
        final desks = scene.furniture
            .where((f) =>
                f.roomId == agent.profile.homeRoomId &&
                f.kind == FurnitureKind.desk)
            .toList()
          ..sort((a, b) => (a.position - agent.position)
              .length
              .compareTo((b.position - agent.position).length));
        if (desks.isNotEmpty) {
          final delta = desks.first.position - agent.position;
          agent.heading = math.atan2(delta.x, delta.z);
        }
      }
    }
  }

  void setSimulationRunning(bool running) {
    if (running) {
      simulation.start();
    } else {
      simulation.pause();
    }
    _syncRoutines();
    _notify();
  }

  void setAgentFreeDay(String id, bool enabled) {
    simulation.social?.coordinator.cancelForAgent(id, simulation.clock.now,
        reason: 'Cambió el turno del personaje.');
    simulation.routines.setShift(id,
        enabled ? ShiftState.freeDay : ShiftState.onDuty, simulation.clock.now);
    if (simulation.running) simulation.routines.update(0, simulation.clock.now);
    _syncRoutines();
    _notify();
  }

  void setSimulatedHour(int hour, [int minute = 0]) {
    simulation.setHour(hour, minute);
    if (simulation.running) simulation.routines.update(0, simulation.clock.now);
    _syncRoutines();
    _notify();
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

  bool sendToClub(String id,
      {RoutineActivity activity = RoutineActivity.dancing}) {
    cancelSocialInteraction(id);
    final agent = scene.agents.firstWhere((a) => a.profile.id == id);
    if (agent.walking ||
        (agent.dancing && activity == RoutineActivity.dancing)) {
      return false;
    }
    final moved =
        routineWorld.moveToRoom(id, 'club', forWork: false, activity: activity);
    if (moved) {
      simulation.routines
          .manualActivity(id, activity, clubRoom.id, simulation.clock.now);
      _followManual(agent, clubRoom);
      _syncRoutines();
      _notify();
    }
    return moved;
  }

  bool returnFromClub(String id) {
    cancelSocialInteraction(id);
    final agent = scene.agents.firstWhere((a) => a.profile.id == id);
    if (agent.walking) return false;
    final target = id == 'luna'
        ? const V3(53, 0, 12)
        : V3(agent.profile.tileX, 0, agent.profile.tileY);
    final room = navigation.roomAt(target);
    final atWork =
        simulation.routines.statusFor(id).shiftState == ShiftState.onDuty &&
            simulation.tasks.workStateFor(id).isActive;
    final action = atWork
        ? RoutineActivity.work
        : id == 'luna'
            ? RoutineActivity.resting
            : RoutineActivity.waiting;
    final moved = room != null &&
        routineWorld.moveToRoom(id, room.id, forWork: atWork, activity: action);
    if (moved) {
      simulation.routines
          .manualActivity(id, action, room.id, simulation.clock.now);
      _followManual(agent, room);
      _syncRoutines();
      _notify();
    }
    return moved;
  }

  void cancelSocialInteraction(String id) {
    if (simulation.social?.coordinator
            .cancelForAgent(id, simulation.clock.now) ==
        true) {
      _syncRoutines();
      _notify();
    }
  }

  bool _walkTo(OfficeAgent agent, V3 target, OfficeRoom destination,
      {bool followCamera = true,
      bool showNotice = true,
      OfficeInteractionPoint? point}) {
    if (!movement.moveTo(agent, target, destination, point: point)) {
      if (showNotice) {
        notice =
            'No hay paso libre hacia ${destination.name}. Revisa la puerta y el mobiliario.';
        _notify();
      }
      return false;
    }
    if (showNotice) notice = null;
    if (followCamera && agent.walking) {
      focusRoom(navigation.roomAt(agent.position) ?? destination);
      camera3d.target = agent.position + const V3(0, .65, 0);
      _followAgentId = agent.profile.id;
    } else if (followCamera) {
      focusRoom(destination);
    }
    if (followCamera || showNotice) _notify();
    return true;
  }

  void _followManual(OfficeAgent agent, OfficeRoom destination) {
    if (agent.walking) {
      focusRoom(navigation.roomAt(agent.position) ?? destination);
      _followAgentId = agent.profile.id;
      camera3d.target = agent.position + const V3(0, .65, 0);
    } else {
      focusRoom(destination);
    }
  }

  void toggleAtlasWalk() {
    final atlas =
        scene.agents.where((a) => a.profile.id == 'atlas').firstOrNull;
    if (atlas == null || atlas.walking) return;
    final target = _atlasAtDesk ? const V3(39, 0, 10) : const V3(37, 0, 9);
    if (_walkTo(
        atlas, target, officeRooms.firstWhere((r) => r.id == 'research'))) {
      _atlasAtDesk = !_atlasAtDesk;
      final atWork = simulation.routines.statusFor('atlas').shiftState ==
              ShiftState.onDuty &&
          simulation.tasks.workStateFor('atlas').isActive;
      simulation.routines.manualActivity(
          'atlas',
          atWork ? RoutineActivity.work : RoutineActivity.waiting,
          'research',
          simulation.clock.now);
      _syncRoutines();
      _notify();
    }
  }

  void release() {
    if (_released) return;
    pauseEngine();
    _released = true;
    simulation.dispose();
    movement.dispose();
    renderer.dispose();
    changes.dispose();
  }
}
