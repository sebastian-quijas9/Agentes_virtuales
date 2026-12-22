import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/effects.dart';
import 'package:flame/game.dart';
import 'package:flutter/services.dart';

import '../../agents/domain/agent_profile.dart';

/// Maqueta isométrica con suelo, mobiliario y agentes en capas de profundidad.
class NexusOfficeGame extends FlameGame {
  NexusOfficeGame({required this.agents});
  final Map<String, SpriteComponent> _agentSprites = {};

  bool _atlasAtDesk = true;
  bool _atlasMoving = false;

  final List<AgentProfile> agents;

  static const double worldWidth = 3800;
  static const double worldHeight = 2010;
  static const double minZoom = 0.12;
  static const double maxZoom = 2.4;

  static const double originX = 1540;
  static const double originY = 155;
  static const double halfTileWidth = 32;
  static const double halfTileHeight = 16;

  Size _viewport = Size.zero;
  bool _cameraReady = false;
  double _agentWidth = 184;
  double _agentHeight = 164;

  double get _overviewZoom => (_viewport.width / 820).clamp(0.5, 0.82);

  @override
  Color backgroundColor() => const Color(0xFF152732);

  @override
  Future<void> onLoad() async {
    await super.onLoad();

    final scene = jsonDecode(
      await rootBundle.loadString('assets/images/office_scene.json'),
    ) as Map<String, dynamic>;
    final agentSize = scene['agentSize'] as List<dynamic>;
    _agentWidth = (agentSize[0] as num).toDouble();
    _agentHeight = (agentSize[1] as num).toDouble();
    final map = await images.load('office_floor.png');
    await world.add(
      SpriteComponent(
        sprite: Sprite(map),
        position: Vector2.zero(),
        size: Vector2(worldWidth, worldHeight),
        priority: 0,
        paint: Paint()..filterQuality = FilterQuality.medium,
      ),
    );

    // Un atlas compartido evita una textura por mueble. Cada objeto conserva
    // su posición y profundidad para mezclarse correctamente con los agentes.
    final atlas = await images.load('office_objects.png');
    final furniture = <SpriteComponent>[];
    for (final object in scene['objects'] as List<dynamic>) {
      final entry = object as Map<String, dynamic>;
      final source = (entry['source'] as List<dynamic>).cast<num>();
      final position = (entry['position'] as List<dynamic>).cast<num>();
      furniture.add(
        SpriteComponent(
          sprite: Sprite(
            atlas,
            srcPosition: Vector2(source[0].toDouble(), source[1].toDouble()),
            srcSize: Vector2(source[2].toDouble(), source[3].toDouble()),
          ),
          position: Vector2(position[0].toDouble(), position[1].toDouble()),
          size: Vector2(source[2].toDouble(), source[3].toDouble()),
          priority: (entry['depth'] as num).round() + 100,
          paint: Paint()..filterQuality = FilterQuality.medium,
        ),
      );
    }
    await world.addAll(furniture);

    // Cada avatar existe como componente independiente del escenario.
    for (final agent in agents) {
      final portrait = await images.load(agent.avatarAsset);

      final component = _OfficeAgent(
        sprite: Sprite(portrait),
        position: tileToWorld(agent.tileX, agent.tileY),
        size: Vector2(_agentWidth, _agentHeight),
        phase: _agentSprites.length * 1.3,
      );

      await world.add(component);

      _agentSprites[agent.id] = component;
    }
  }

  Vector2 tileToWorld(double x, double y) => Vector2(
        originX + (x - y) * halfTileWidth,
        originY + (x + y) * halfTileHeight,
      );

  void updateViewport(Size viewport) {
    if (viewport.isEmpty) return;
    _viewport = viewport;
    if (_cameraReady) {
      _clampCamera();
      return;
    }
    _cameraReady = true;
    resetCamera();
  }

  double get currentZoom => camera.viewfinder.zoom;

  Vector2 screenToWorld(Offset screenPoint) {
    final z = currentZoom;
    final center = camera.viewfinder.position;
    return Vector2(
      center.x + (screenPoint.dx - _viewport.width / 2) / z,
      center.y + (screenPoint.dy - _viewport.height / 2) / z,
    );
  }

  void panBy(Offset screenDelta) {
    if (!_cameraReady) return;
    final center = camera.viewfinder.position;
    camera.viewfinder.position = Vector2(
      center.x - screenDelta.dx / currentZoom,
      center.y - screenDelta.dy / currentZoom,
    );
    _clampCamera();
  }

  void zoomAt(double requestedZoom, Offset focalPoint) {
    if (!_cameraReady) return;
    final before = screenToWorld(focalPoint);
    camera.viewfinder.zoom = requestedZoom.clamp(minZoom, maxZoom).toDouble();
    final after = screenToWorld(focalPoint);
    camera.viewfinder.position = camera.viewfinder.position + before - after;
    _clampCamera();
  }

  void zoomBy(double multiplier) => zoomAt(
        currentZoom * multiplier,
        Offset(_viewport.width / 2, _viewport.height / 2),
      );

  void focusOnTile(double x, double y, {double? zoom}) {
    if (!_cameraReady) return;
    camera.viewfinder.position = tileToWorld(x, y);
    if (zoom != null) {
      camera.viewfinder.zoom = zoom.clamp(minZoom, maxZoom).toDouble();
    }
    _clampCamera();
  }

  void resetCamera() => focusOnTile(26, 21, zoom: _overviewZoom);

  AgentProfile? agentAt(Offset screenPoint) {
    if (!_cameraReady) return null;
    final worldPoint = screenToWorld(screenPoint);
    final byDepth = [...agents]..sort((a, b) {
        final ay = _agentSprites[a.id]?.position.y ?? 0;
        final by = _agentSprites[b.id]?.position.y ?? 0;
        return by.compareTo(ay);
      });
    for (final agent in byDepth) {
      final foot = _agentSprites[agent.id]?.position ??
          tileToWorld(agent.tileX, agent.tileY);
      if ((worldPoint.x - foot.x).abs() <= _agentWidth / 2 &&
          worldPoint.y >= foot.y - _agentHeight &&
          worldPoint.y <= foot.y + 10) {
        return agent;
      }
    }
    return null;
  }

  void toggleAtlasWalk() {
    final atlas = _agentSprites['atlas'];

    if (atlas == null || _atlasMoving) return;

    _atlasMoving = true;

    final destination = _atlasAtDesk ? tileToWorld(39, 10) : tileToWorld(37, 9);

    focusOnTile(38, 9, zoom: math.max(currentZoom, 0.72));
    atlas.add(
      MoveToEffect(
        destination,
        EffectController(duration: 1.8),
        onComplete: () {
          _atlasAtDesk = !_atlasAtDesk;
          _atlasMoving = false;
        },
      ),
    );
  }

  void _clampCamera() {
    if (!_cameraReady) return;
    final z = math.max(currentZoom, 0.01);
    final halfWidth = _viewport.width / (2 * z);
    final halfHeight = _viewport.height / (2 * z);
    final minX = math.min(halfWidth, worldWidth / 2);
    final maxX = math.max(worldWidth - halfWidth, worldWidth / 2);
    final minY = math.min(halfHeight, worldHeight / 2);
    final maxY = math.max(worldHeight - halfHeight, worldHeight / 2);
    final c = camera.viewfinder.position;
    camera.viewfinder.position = Vector2(
      c.x.clamp(minX, maxX).toDouble(),
      c.y.clamp(minY, maxY).toDouble(),
    );
  }
}

class _OfficeAgent extends SpriteComponent {
  _OfficeAgent({
    required super.sprite,
    required super.position,
    required super.size,
    required this.phase,
  }) : super(
          anchor: Anchor.bottomCenter,
          paint: Paint()..filterQuality = FilterQuality.medium,
        );

  final double phase;
  double _elapsed = 0;

  @override
  void update(double dt) {
    super.update(dt);
    _elapsed += dt;
    // Respiración sutil, manteniendo los pies anclados al suelo.
    scale.y = 1 + math.sin(_elapsed * 2 + phase) * 0.006;
    final depth = position.y.round() + 100;
    if (priority != depth) priority = depth;
  }
}
