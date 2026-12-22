import 'dart:convert';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flutter/material.dart' hide Image;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_lab/features/agents/data/mock_agent_repository.dart';
import 'package:nexus_lab/features/office/game/nexus_office_game.dart';
import 'package:nexus_lab/main.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('El atlas generado coincide con las coordenadas del juego', () async {
    final scene = jsonDecode(
      await rootBundle.loadString('assets/images/office_scene.json'),
    ) as Map<String, dynamic>;
    expect(scene['world'], [
      NexusOfficeGame.worldWidth,
      NexusOfficeGame.worldHeight,
    ]);
    expect(scene['projection'], [
      NexusOfficeGame.originX,
      NexusOfficeGame.originY,
      NexusOfficeGame.halfTileWidth,
      NexusOfficeGame.halfTileHeight,
    ]);
    final bytes = await rootBundle.load('assets/images/office_objects.png');
    final codec = await instantiateImageCodec(bytes.buffer.asUint8List());
    final atlas = (await codec.getNextFrame()).image;
    addTearDown(atlas.dispose);
    addTearDown(codec.dispose);
    for (final object in scene['objects'] as List<dynamic>) {
      final source = (object['source'] as List<dynamic>).cast<num>();
      expect(source[0], greaterThanOrEqualTo(0));
      expect(source[1], greaterThanOrEqualTo(0));
      expect(source[0] + source[2], lessThanOrEqualTo(atlas.width));
      expect(source[1] + source[3], lessThanOrEqualTo(atlas.height));
    }
  });

  testWidgets('La oficina carga las capas y permite navegar y tocar un agente',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    late NexusOfficeGame game;
    await tester.runAsync(() async {
      await tester.pumpWidget(const NexusLabApp());
      game = tester
          .widget<GameWidget<NexusOfficeGame>>(
            find.byType(GameWidget<NexusOfficeGame>),
          )
          .game!;
      await game.toBeLoaded();
    });
    await tester.pump(const Duration(milliseconds: 100));
    game.pauseEngine();
    expect(tester.takeException(), isNull);
    expect(game.world.children.whereType<SpriteComponent>().length,
        greaterThan(150));

    await tester.tap(find.text('Áreas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Desarrollo'));
    await tester.pumpAndSettle();
    expect(game.currentZoom, closeTo(0.72, 0.00001));
    final byte = MockAgentRepository.agents.firstWhere((a) => a.id == 'byte');
    final foot = game.tileToWorld(byte.tileX, byte.tileY);
    final center = game.camera.viewfinder.position;
    final tap = Offset(
      (foot.x - center.x) * game.currentZoom + 195,
      (foot.y - center.y - 70) * game.currentZoom + 422,
    );
    expect(game.agentAt(tap)?.id, 'byte');
    await tester.tapAt(tap);
    await tester.pumpAndSettle();
    expect(find.text('Desarrollador web'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
