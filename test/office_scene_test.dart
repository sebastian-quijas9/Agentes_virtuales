import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flutter/material.dart' hide Image;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_lab/features/agents/data/mock_agent_repository.dart';
import 'package:nexus_lab/features/office/data/office_layout_store.dart';
import 'package:nexus_lab/features/office/game/nexus_office_game.dart';
import 'package:nexus_lab/features/office/game/three_d/geometry.dart';
import 'package:nexus_lab/features/office/game/three_d/office_models.dart';
import 'package:nexus_lab/features/office/game/three_d/office_scene.dart';
import 'package:nexus_lab/features/office/presentation/office_screen.dart';
import 'package:nexus_lab/features/agents/presentation/agent_colors.dart';
import 'office_navigation_test.dart' show expectDoorCrossings;

class MemoryLayoutStore implements OfficeLayoutStore {
  String? value;
  bool fail = false;
  final writes = <String>[];
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String next) async {
    if (fail) throw Exception('Disco no disponible');
    writes.add(next);
    value = next;
  }
}

NexusOfficeGame makeGame([MemoryLayoutStore? store]) => NexusOfficeGame(
    agents: MockAgentRepository.agents,
    autoStartSimulation: false,
    layoutStore: store ?? MemoryLayoutStore())
  ..updateViewport(const Size(390, 844));

Furniture isolatedDesk(OfficeScene scene) {
  scene.furniture.clear();
  final desk = Furniture(
      id: 'desk',
      label: 'Mesa',
      kind: FurnitureKind.desk,
      x: 9,
      z: 8,
      width: 3.3,
      depth: 1.6,
      height: 1.9,
      roomId: 'direction');
  scene.furniture.add(desk);
  return desk;
}

void finishWalking(NexusOfficeGame game) {
  for (var i = 0; i < 2400; i++) {
    if (game.scene.agents.every((agent) => !agent.walking)) return;
    game.update(.05);
  }
  fail('Los agentes no alcanzaron su destino por un recorrido libre.');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Recentrar ofrece una vista frontal de toda la oficina en cada pantalla',
      () {
    final game = makeGame();
    const padding = EdgeInsets.fromLTRB(0, 32, 0, 24);
    for (final size in [
      const Size(320, 640),
      const Size(390, 844),
      const Size(844, 390),
      const Size(1440, 1000),
      const Size(280, 1200)
    ]) {
      game.updateViewport(size, viewPadding: padding);
      game.orbitBy(const Offset(50, 20));
      game.panBetween(Offset.zero, const Offset(30, 20));
      game.zoomBy(2);
      game.resetCamera();
      expect(game.camera3d.yaw, 0);
      expect(game.camera3d.target.x, 31);
      expect(game.camera3d.target.z, 22);
      final visible = Rect.fromLTRB(12, padding.top + 60, size.width - 12,
          size.height - padding.bottom - 80);
      for (final x in [0.0, 62.0]) {
        for (final y in [-.45, 5.5]) {
          for (final z in [0.0, 44.0]) {
            final point = game.project(V3(x, y, z));
            expect(point, isNotNull);
            expect(visible.contains(point!), isTrue,
                reason: 'Extremo ($x, $y, $z) fuera de $size: $point');
          }
        }
      }
      final overview = game.camera3d.distance;
      game.zoomBy(1 / 1.2);
      expect(game.camera3d.distance, greaterThan(overview));
      game.zoomBy(1.2);
      expect(game.camera3d.distance, closeTo(overview, 1e-7));
    }
    game.release();
  });

  test('La vista general se adapta al tamaño y conserva una exploración manual',
      () {
    final game = makeGame();
    final portraitDistance = game.camera3d.distance;
    game.updateViewport(const Size(1440, 1000));
    expect(game.camera3d.distance, lessThan(portraitDistance));
    expect(game.camera3d.yaw, 0);
    game.orbitBy(const Offset(50, 20));
    game.panBetween(Offset.zero, const Offset(20, 20));
    final yaw = game.camera3d.yaw, distance = game.camera3d.distance;
    final target = game.camera3d.target;
    game.updateViewport(const Size(390, 844));
    expect(game.camera3d.yaw, yaw);
    expect(game.camera3d.distance, distance);
    expect((game.camera3d.target - target).length, 0);
    game.release();
  });

  test('La cámara da una vuelta completa y los rayos recuperan el suelo', () {
    final camera = OrbitCamera();
    const viewport = Size(390, 844), ground = V3(26, 0, 23);
    for (final yaw in [0.0, .8, math.pi, math.pi * 1.5]) {
      camera.yaw = yaw;
      for (final pitch in [.4, .8, 1.3]) {
        camera.pitch = pitch;
        final frame = camera.frame(viewport);
        final projected = frame.project(ground)!;
        final recovered = frame.onGround(projected.point)!;
        expect(recovered.x, closeTo(ground.x, 1e-7));
        expect(recovered.z, closeTo(ground.z, 1e-7));
      }
    }
    camera.yaw = .7;
    final original = camera.frame(viewport).project(const V3(27, 1, 24))!.point;
    camera.yaw += math.pi;
    final opposite = camera.frame(viewport).project(const V3(27, 1, 24))!.point;
    expect((opposite - original).distance, greaterThan(20));
    camera.yaw += math.pi;
    final fullTurn = camera.frame(viewport).project(const V3(27, 1, 24))!.point;
    expect((fullTurn - original).distance, lessThan(1e-7));
    expect(
        camera.frame(viewport).project(
            camera.frame(viewport).eye - camera.frame(viewport).forward),
        isNull);
  });

  test(
      'El desplazamiento sigue la vista en todos los ángulos y niveles de zoom',
      () {
    const viewport = Size(390, 844);
    for (final yaw in [0.0, math.pi / 2, math.pi, math.pi * 1.5]) {
      for (final pitch in [.30, .8, 1.43]) {
        for (final distance in [8.0, 29.0, 105.0]) {
          final camera = OrbitCamera()
            ..target = const V3(31, 0, 22)
            ..yaw = yaw
            ..pitch = pitch
            ..distance = distance;
          final point = camera.target;
          final before = camera.frame(viewport).project(point)!.point;
          camera.pan(const Offset(150, 120), const Offset(160, 128), viewport);
          final after = camera.frame(viewport).project(point)!.point;
          expect(after.dx, greaterThan(before.dx));
          expect(after.dy, greaterThan(before.dy));
          expect((after - before).distance, lessThan(20));
          expect(camera.target.y, 0);
        }
      }
    }
  });

  test('El desplazamiento cerca del horizonte es estable y respeta la planta',
      () {
    final camera = OrbitCamera()..pitch = .30;
    const center = V3(31, .4, 22), viewport = Size(390, 844);
    camera.target = center;
    camera.pan(const Offset(180, 0), const Offset(200, 15), viewport);
    final atTop = camera.target;
    camera.target = center;
    camera.pan(const Offset(180, 600), const Offset(200, 615), viewport);
    expect((camera.target - atTop).length, lessThan(1e-7));
    final near = (camera.target - center).length;
    camera.target = center;
    camera.distance *= 2;
    camera.pan(const Offset(180, 600), const Offset(200, 615), viewport);
    expect((camera.target - center).length, closeTo(near * 2, 1e-7));
    camera.pan(Offset.zero, const Offset(1e6, -1e6), viewport);
    expect(camera.target.x, inInclusiveRange(0, 62));
    expect(camera.target.z, inInclusiveRange(0, 44));
    final bounded = camera.target;
    camera.pan(Offset.zero, const Offset(double.nan, 20), viewport);
    expect((camera.target - bounded).length, 0);
  });

  test('La selección intersecta una mesa girada desde los cuatro lados', () {
    final scene = OfficeScene([]), camera = OrbitCamera();
    final desk = isolatedDesk(scene)..yaw = .62;
    camera.target = desk.position + const V3(0, .5, 0);
    camera.distance = 15;
    for (final yaw in [0.0, math.pi / 2, math.pi, math.pi * 1.5]) {
      camera.yaw = yaw;
      final frame = camera.frame(const Size(900, 700));
      final center = frame.project(desk.position + const V3(0, .9, 0))!.point;
      expect(desk.hit(frame.ray(center)), isNotNull);
      expect(desk.hit(const Ray3(V3(0, 5, 0), V3(0, -1, 0))), isNull);
    }
  });

  test('Mover y girar respeta paredes, otros muebles y datos inválidos', () {
    final scene = OfficeScene([]), desk = isolatedDesk(scene);
    expect(scene.tryTransform(desk, 10, 8, math.pi / 2), isTrue);
    expect(desk.yaw, closeTo(math.pi / 2, 1e-8));
    scene.furniture.add(Furniture(
        id: 'block',
        label: 'Silla',
        kind: FurnitureKind.chair,
        x: 12,
        z: 8,
        width: 1,
        depth: 1,
        height: 1.4,
        roomId: 'direction'));
    expect(scene.tryTransform(desk, 12, 8, 0), isFalse);
    expect(desk.x, 10);
    expect(scene.tryTransform(desk, 61.5, 43, math.pi / 4), isFalse);
    expect(scene.tryTransform(desk, double.nan, 8, 0), isFalse);
    desk.restore({'x': 1e99, 'z': 8, 'yaw': 0});
    expect(desk.x, 10);
  });

  test('La distribución se guarda en orden, se recupera y permite deshacer',
      () async {
    final store = MemoryLayoutStore(), game = makeGame(store);
    final desk =
        game.scene.furniture.firstWhere((f) => f.kind == FurnitureKind.desk);
    game.selected = desk;
    final before = game.scene.serialize();
    expect(game.rotateSelected(.1), isTrue);
    final after = game.scene.serialize();
    await game.persistLayout();
    expect(store.value, after);
    final restored = makeGame(store);
    await restored.onLoad();
    expect(restored.scene.serialize(), after);
    game.undoLayout();
    await game.persistLayout();
    expect(game.scene.serialize(), before);
    expect(store.value, before);
    game.release();
    restored.release();
  });

  test('Un fallo al guardar se muestra y permite reintentar', () async {
    final store = MemoryLayoutStore()..fail = true;
    final game = makeGame(store);
    await game.persistLayout();
    expect(game.saveFailed, isTrue);
    expect(game.notice, contains('No se guardó'));
    store.fail = false;
    await game.persistLayout();
    expect(game.saveFailed, isFalse);
    expect(game.notice, isNull);
    expect(store.value, game.scene.serialize());
    game.release();
  });

  test('Los agentes con actividad de baile bailan en la pista y paran al salir',
      () {
    final game = makeGame();
    expect(game.isDancing('luna'), isTrue);
    expect(game.isDancing('byte'), isFalse);
    expect(game.sendToClub('byte'), isTrue);
    expect(game.isDancing('byte'), isFalse);
    finishWalking(game);
    expect(game.isDancing('byte'), isTrue);
    expect(game.dancingCount, 2);
    final byte = game.scene.agents.firstWhere((a) => a.profile.id == 'byte');
    final first = byte.poseAt(.1), second = byte.poseAt(.35);
    expect((first.leftArm - second.leftArm).abs(), greaterThan(.05));
    expect((first.step - second.step).abs(), greaterThan(.05));
    final active =
        OfficeModels.club(game.scene, .4).where((f) => f.emissive).length;
    game.returnFromClub('byte');
    finishWalking(game);
    game.returnFromClub('luna');
    finishWalking(game);
    expect(game.isDancing('byte'), isFalse);
    expect(game.isDancing('luna'), isFalse);
    expect(game.scene.clubActive, isFalse);
    final idle =
        OfficeModels.club(game.scene, .4).where((f) => f.emissive).length;
    expect(active, greaterThan(idle));
    game.release();
  });

  test(
      'Los agentes caminan sin teletransportarse y solo cruzan puertas abiertas',
      () {
    final game = makeGame();
    final byte = game.scene.agents.firstWhere((a) => a.profile.id == 'byte');
    final origin = byte.position;
    expect(game.sendToClub('byte'), isTrue);
    expect((byte.position - origin).length, 0);
    expect(byte.walking, isTrue);
    var crossings = 0;
    for (var i = 0; i < 1800 && byte.walking; i++) {
      final previous = byte.position;
      game.update(.05);
      expect((byte.position - previous).length, lessThanOrEqualTo(.180001));
      expectDoorCrossings([previous, byte.position], game.scene.doors);
      for (final door in game.scene.doors) {
        if ((previous.x - door.center.x) * (byte.position.x - door.center.x) <
                0 &&
            (byte.position.z - door.center.z).abs() < OfficeDoor.width / 2) {
          expect(door.openness, greaterThanOrEqualTo(.9));
          crossings++;
        }
      }
    }
    expect(byte.walking, isFalse);
    expect(byte.dancing, isTrue);
    expect(crossings, greaterThanOrEqualTo(2));
    expect(game.returnFromClub('byte'), isTrue);
    expect(byte.dancing, isFalse);
    finishWalking(game);
    expect(game.navigation.roomAt(byte.position)?.id, 'development');
    for (var i = 0; i < 40; i++) {
      game.update(.05);
    }
    expect(game.scene.doors.every((d) => d.openness == 0), isTrue);
    game.release();
  });

  test(
      'El seguimiento de un recorrido se puede cancelar al explorar manualmente',
      () {
    final game = makeGame();
    expect(game.sendToClub('byte'), isTrue);
    game.orbitBy(const Offset(20, 0));
    final target = game.camera3d.target;
    for (var i = 0; i < 15; i++) {
      game.update(.05);
    }
    expect((game.camera3d.target - target).length, 0);
    expect(game.scene.agents.firstWhere((a) => a.profile.id == 'byte').walking,
        isTrue);
    game.release();
  });

  test('Todos los agentes completan juntos los recorridos de ida y vuelta', () {
    final game = makeGame();
    for (final agent in game.scene.agents.where((a) => !a.inClub)) {
      expect(game.sendToClub(agent.profile.id), isTrue,
          reason: agent.profile.name);
    }
    finishWalking(game);
    expect(game.scene.agents.every((a) => a.dancing), isTrue);
    for (final agent in game.scene.agents) {
      expect(game.returnFromClub(agent.profile.id), isTrue,
          reason: agent.profile.name);
    }
    for (var i = 0; i < 2400 && game.scene.agents.any((a) => a.walking); i++) {
      final previous = [for (final agent in game.scene.agents) agent.position];
      game.update(.05);
      for (var j = 0; j < previous.length; j++) {
        final agent = game.scene.agents[j];
        expectDoorCrossings([previous[j], agent.position], game.scene.doors);
      }
    }
    expect(game.scene.agents.any((a) => a.walking), isFalse);
    expect(game.scene.clubActive, isFalse);
    for (final agent in game.scene.agents) {
      final home = agent.profile.id == 'luna'
          ? const V3(53, 0, 12)
          : V3(agent.profile.tileX, 0, agent.profile.tileY);
      expect(game.navigation.roomAt(agent.position)?.id,
          game.navigation.roomAt(home)?.id,
          reason: agent.profile.name);
    }
    game.release();
  });

  testWidgets('La oficina gira, navega, abre fichas y envía un agente al club',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    late NexusOfficeGame game;
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: OfficeScreen(
              layoutStore: MemoryLayoutStore(), autoStartSimulation: false)));
      game = tester
          .widget<GameWidget<NexusOfficeGame>>(
              find.byType(GameWidget<NexusOfficeGame>))
          .game!;
      await game.toBeLoaded();
    });
    await tester.pump(const Duration(milliseconds: 100));
    game.pauseEngine();
    expect(tester.takeException(), isNull);
    expect(game.renderer.lastTriangleCount, greaterThan(500));
    final cachedFrames = game.renderer.staticRasterizations;
    final cachedRecorder = PictureRecorder();
    game.elapsed += .2;
    game.render(Canvas(cachedRecorder));
    cachedRecorder.endRecording().dispose();
    expect(game.renderer.staticRasterizations, cachedFrames);
    final yaw = game.camera3d.yaw;
    await tester.tap(find.byTooltip('Girar cámara a la derecha'));
    await tester.pump();
    expect(game.camera3d.yaw, isNot(yaw));
    expect(find.text('Amueblar'), findsNothing);
    expect(find.text('Mover'), findsNothing);
    expect(find.byType(PopupMenuButton<String>), findsNothing);
    final layoutBefore = game.scene.serialize();
    final targetBefore = game.camera3d.target;
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.dragFrom(const Offset(160, 300), const Offset(45, 30));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    expect((game.camera3d.target - targetBefore).length, greaterThan(.1));
    final first = await tester.createGesture(pointer: 1);
    final second = await tester.createGesture(pointer: 2);
    await first.down(const Offset(120, 300));
    await first.moveTo(const Offset(145, 300));
    final beforeSecondFinger = game.camera3d.target;
    final distanceBeforeSecondFinger = game.camera3d.distance;
    await second.down(const Offset(245, 300));
    await first.moveTo(const Offset(145, 300));
    expect((game.camera3d.target - beforeSecondFinger).length, lessThan(1e-7));
    expect(game.camera3d.distance, closeTo(distanceBeforeSecondFinger, 1e-7));
    await first.moveTo(const Offset(165, 320));
    await second.moveTo(const Offset(265, 320));
    expect((game.camera3d.target - beforeSecondFinger).length, greaterThan(.1));
    final panOnScreen =
        game.project(beforeSecondFinger)! - const Offset(195, 422);
    expect(panOnScreen.distance, lessThan(50));
    final distanceBeforePinch = game.camera3d.distance;
    await first.moveTo(const Offset(145, 320));
    await second.moveTo(const Offset(285, 320));
    expect(game.camera3d.distance, lessThan(distanceBeforePinch));
    final beforeLifting = game.camera3d.target;
    final distanceBeforeLifting = game.camera3d.distance;
    await second.up();
    await first.moveTo(const Offset(145, 320));
    expect((game.camera3d.target - beforeLifting).length, lessThan(1e-7));
    expect(game.camera3d.distance, closeTo(distanceBeforeLifting, 1e-7));
    final yawAfterPan = game.camera3d.yaw;
    await first.moveTo(const Offset(175, 330));
    expect(game.camera3d.yaw, isNot(yawAfterPan));
    expect((game.camera3d.target - beforeLifting).length, lessThan(1e-7));
    await first.up();
    expect(game.scene.serialize(), layoutBefore);
    await tester.tap(find.text('Áreas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desarrollo'));
    await tester.pumpAndSettle();
    expect(game.camera3d.target.x, 39);
    final agent = game.scene.agents.firstWhere((a) => a.profile.id == 'byte');
    final point = game.project(agent.position + const V3(0, 2.95, 0))!;
    // El bucle está pausado durante el test; actualizar las etiquetas del cuadro.
    final recorder = PictureRecorder();
    game.render(Canvas(recorder));
    recorder.endRecording().dispose();
    expect(game.agentAt(point)?.id, 'byte');
    await tester.tapAt(point);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('Desarrollador web'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Desarrollador web')).style?.color,
        AgentColors.role);
    expect(
        tester.widget<Text>(find.text('BYTE')).style?.color, AgentColors.name);
    expect(AgentColors.name, isNot(AgentColors.role));
    await tester.tap(find.text('Enviar al club'));
    await tester.pumpAndSettle();
    expect(agent.walking, isTrue);
    expect(game.isDancing('byte'), isFalse);
    finishWalking(game);
    await tester.pumpAndSettle();
    expect(game.isDancing('byte'), isTrue);
    expect(game.dancingCount, 2);
    expect(find.text('Amueblar'), findsNothing);
    expect(find.text('Mover'), findsNothing);
    expect(find.byTooltip('Recentrar cámara'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Los controles unificados caben en móvil y horizontal',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(320, 640);
    late NexusOfficeGame game;
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: OfficeScreen(
              layoutStore: MemoryLayoutStore(), autoStartSimulation: false)));
      game = tester
          .widget<GameWidget<NexusOfficeGame>>(
              find.byType(GameWidget<NexusOfficeGame>))
          .game!;
      await game.toBeLoaded();
    });
    await tester.pump(const Duration(milliseconds: 100));
    game.pauseEngine();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
