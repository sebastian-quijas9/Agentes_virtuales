import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/game.dart';
import 'package:flutter/material.dart' hide Image;
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_lab/features/agents/data/mock_agent_repository.dart';
import 'package:nexus_lab/features/office/data/office_layout_store.dart';
import 'package:nexus_lab/features/office/game/nexus_office_game.dart';
import 'package:nexus_lab/features/office/game/three_d/geometry.dart';
import 'package:nexus_lab/features/office/game/three_d/office_models.dart';
import 'package:nexus_lab/features/office/game/three_d/office_scene.dart';
import 'package:nexus_lab/features/office/presentation/office_screen.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

  test('Todos los ocupantes del club bailan por ubicación y paran al salir',
      () {
    final game = makeGame();
    expect(game.isDancing('luna'), isTrue);
    expect(game.isDancing('byte'), isFalse);
    game.sendToClub('byte');
    expect(game.isDancing('byte'), isTrue);
    expect(game.dancingCount, 2);
    final byte = game.scene.agents.firstWhere((a) => a.profile.id == 'byte');
    final first = byte.poseAt(.1), second = byte.poseAt(.35);
    expect((first.leftArm - second.leftArm).abs(), greaterThan(.05));
    expect((first.step - second.step).abs(), greaterThan(.05));
    final active =
        OfficeModels.club(game.scene, .4).where((f) => f.emissive).length;
    game.returnFromClub('byte');
    game.returnFromClub('luna');
    expect(game.isDancing('byte'), isFalse);
    expect(game.isDancing('luna'), isFalse);
    expect(game.scene.clubActive, isFalse);
    final idle =
        OfficeModels.club(game.scene, .4).where((f) => f.emissive).length;
    expect(active, greaterThan(idle));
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
          home: OfficeScreen(layoutStore: MemoryLayoutStore())));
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
    await tester.tap(find.text('Enviar al club'));
    await tester.pumpAndSettle();
    expect(game.isDancing('byte'), isTrue);
    expect(find.text('Club · 2'), findsOneWidget);
    await tester.tap(find.text('Amueblar'));
    await tester.pumpAndSettle();
    expect(game.interaction, OfficeInteraction.furnish);
    final booth = game.scene.dj!;
    await tester.tapAt(game.project(booth.position + const V3(0, .8, 0))!);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(game.selected?.id, booth.id);
    await tester.tap(find.byTooltip('Girar mueble 15° a la derecha'));
    await tester.pumpAndSettle();
    expect(booth.yaw, closeTo(math.pi / 12, 1e-8));
    await tester.tap(find.byTooltip('Deshacer cambio'));
    await tester.pumpAndSettle();
    expect(booth.yaw, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Los controles y el editor caben en móvil y horizontal',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.physicalSize = const Size(320, 640);
    late NexusOfficeGame game;
    await tester.runAsync(() async {
      await tester.pumpWidget(MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: OfficeScreen(layoutStore: MemoryLayoutStore())));
      game = tester
          .widget<GameWidget<NexusOfficeGame>>(
              find.byType(GameWidget<NexusOfficeGame>))
          .game!;
      await game.toBeLoaded();
    });
    await tester.pump(const Duration(milliseconds: 100));
    game.pauseEngine();
    game.selected = game.scene.furniture.first;
    game.setInteraction(OfficeInteraction.furnish);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(844, 390);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
