import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/painting.dart';

import '../../../agents/presentation/agent_colors.dart';
import 'geometry.dart';
import 'mesh.dart';
import 'office_models.dart';
import 'office_scene.dart';
import '../../../social/domain/social_interaction.dart';
import '../../../social/domain/agent_relationship.dart';

class _FaceOnScreen {
  const _FaceOnScreen(
      this.points, this.depth, this.color, this.layer, this.bounds);
  final List<Offset> points;
  final double depth;
  final Color color;
  final int layer;
  final Rect bounds;
}

/// Proyección en perspectiva de mallas 3D. Los triángulos se envían en lote
/// a Canvas; la geometría estática se vuelve a proyectar al cambiar la cámara.
class OfficeRenderer {
  final Mesh3 _floor = OfficeModels.floor();
  final Map<String, Rect> agentLabels = {};
  final _textCache = <String, TextPainter>{};
  final _paint = Paint()..color = const Color(0xFFFFFFFF);
  Mesh3 _furniture = [];
  Mesh3? _walls;
  int _furnitureRevision = -1;
  int? _projectionKey;
  List<_FaceOnScreen> _staticFaces = [];
  Image? _staticImage;
  int staticRasterizations = 0;
  int lastTriangleCount = 0;
  int lastFrameTriangles = 0;
  int _staticTriangles = 0;
  final _poseProjections = <String, List<_FaceOnScreen>>{};
  final _idleMeshes = <String, (V3, double, int, Mesh3)>{};
  static final _sun = const V3(-.45, 1, .65).normalized;

  static int _compare(_FaceOnScreen a, _FaceOnScreen b) => a.layer == b.layer
      ? b.depth.compareTo(a.depth)
      : a.layer.compareTo(b.layer);

  List<_FaceOnScreen> _project(Mesh3 mesh, CameraFrame camera) {
    final result = <_FaceOnScreen>[];
    final visible = Rect.fromLTWH(
        -80, -80, camera.size.width + 160, camera.size.height + 160);
    for (final face in mesh) {
      if (!face.doubleSided && face.normal.dot(camera.eye - face.center) <= 0) {
        continue;
      }
      final projected = <Offset>[];
      var depth = 0.0, clipped = false;
      for (final p in face.points) {
        final screen = camera.project(p);
        if (screen == null) {
          clipped = true;
          break;
        }
        projected.add(screen.point);
        depth += screen.depth;
      }
      if (clipped || projected.length < 3) continue;
      var minX = double.infinity, minY = double.infinity;
      var maxX = double.negativeInfinity, maxY = double.negativeInfinity;
      for (final p in projected) {
        minX = math.min(minX, p.dx);
        minY = math.min(minY, p.dy);
        maxX = math.max(maxX, p.dx);
        maxY = math.max(maxY, p.dy);
      }
      if (!visible.overlaps(Rect.fromLTRB(minX, minY, maxX, maxY))) continue;
      final light =
          face.emissive ? 1.0 : .70 + math.max(0, face.normal.dot(_sun)) * .30;
      result.add(_FaceOnScreen(
          projected,
          depth / projected.length,
          tint(face.color, light),
          face.layer,
          Rect.fromLTRB(minX, minY, maxX, maxY)));
    }
    result.sort(_compare);
    return result;
  }

  Mesh3 _idleMesh(OfficeAgent agent) {
    final cached = _idleMeshes[agent.profile.id];
    final p = agent.position;
    if (cached != null &&
        cached.$1.x == p.x &&
        cached.$1.y == p.y &&
        cached.$1.z == p.z &&
        cached.$2 == agent.heading &&
        cached.$3 == agent.poseKey) {
      return cached.$4;
    }
    final mesh = OfficeModels.agent(agent, 0);
    _idleMeshes[agent.profile.id] = (p, agent.heading, agent.poseKey, mesh);
    return mesh;
  }

  void prepare(OfficeScene scene) => OfficeModels.prepareAnimations(scene);

  bool _boxVisible(CameraFrame camera, V3 minimum, V3 maximum) {
    Rect? bounds;
    for (final x in [minimum.x, maximum.x]) {
      for (final y in [minimum.y, maximum.y]) {
        for (final z in [minimum.z, maximum.z]) {
          final p = camera.project(V3(x, y, z));
          if (p == null) continue;
          final rect = Rect.fromCenter(center: p.point, width: 2, height: 2);
          bounds = bounds == null ? rect : bounds.expandToInclude(rect);
        }
      }
    }
    return bounds != null &&
        bounds.overlaps((Offset.zero & camera.size).inflate(30));
  }

  void render(Canvas canvas, Size size, OrbitCamera camera, OfficeScene scene,
      double time,
      {Furniture? selected,
      double pixelRatio = 1,
      Set<String> movingAgentIds = const {}}) {
    final frame = camera.frame(size);
    final idle = scene.agents
        .where((agent) =>
            !agent.animated && !movingAgentIds.contains(agent.profile.id))
        .toList();
    final actorsKey = Object.hashAll(scene.agents
        .where((a) => !movingAgentIds.contains(a.profile.id))
        .map((agent) => Object.hash(
            agent.profile.id,
            agent.position.x,
            agent.position.y,
            agent.position.z,
            agent.heading,
            agent.poseKey,
            agent.animated)));
    var openDoors = 0;
    for (var i = 0; i < scene.doors.length; i++) {
      if (scene.doors[i].openness > 0) openDoors |= 1 << i;
    }
    final key = Object.hash(
        camera.yaw,
        camera.pitch,
        camera.distance,
        camera.target.x,
        camera.target.y,
        camera.target.z,
        size.width,
        size.height,
        scene.revision,
        openDoors,
        actorsKey,
        pixelRatio);
    if (_furnitureRevision != scene.revision) {
      _furniture = [
        for (final item in scene.furniture) ...OfficeModels.furniture(item)
      ];
      _furnitureRevision = scene.revision;
    }
    if (_projectionKey != key) {
      _poseProjections.clear();
      _staticFaces = _project([
        ..._floor,
        ..._furniture,
        ...(_walls ??= OfficeModels.walls(scene.doors)),
        for (final door in scene.doors)
          if (door.openness == 0) ...OfficeModels.doorLeaf(door),
        for (final agent in idle) ..._idleMesh(agent)
      ], frame);
      final recorder = PictureRecorder();
      final imageCanvas = Canvas(recorder)..scale(pixelRatio);
      _staticTriangles = _drawFaces(imageCanvas, _staticFaces);
      final picture = recorder.endRecording();
      _staticImage?.dispose();
      _staticImage = picture.toImageSync(
          (size.width * pixelRatio).ceil(), (size.height * pixelRatio).ceil());
      picture.dispose();
      _projectionKey = key;
      staticRasterizations++;
    }
    final image = _staticImage!;
    canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Offset.zero & size,
        Paint()..filterQuality = FilterQuality.low);
    final booth = scene.dj;
    final clubVisible =
        _boxVisible(frame, const V3(49, 0, 25), const V3(60.5, 5.4, 39.5)) ||
            (booth != null &&
                _boxVisible(frame, booth.position + const V3(-3, 0, -2.3),
                    booth.position + const V3(3, 3.5, 1)));
    final dynamic = <_FaceOnScreen>[
      if (clubVisible) ..._project(OfficeModels.club(scene, time), frame),
      for (final door in scene.doors)
        if (door.openness > 0) ..._project(OfficeModels.doorLeaf(door), frame),
    ];
    if (clubVisible && booth != null) {
      final phase = scene.clubActive ? (time * 24).floor() % 48 : 0;
      dynamic.addAll(_poseProjections.putIfAbsent(
          'dj/$phase',
          () => _project(
              OfficeModels.djPerson(booth, time, active: scene.clubActive),
              frame)));
    }
    for (final agent in scene.agents) {
      if ((!agent.animated && !movingAgentIds.contains(agent.profile.id)) ||
          !_boxVisible(frame, agent.position + const V3(-.7, 0, -.7),
              agent.position + const V3(.7, 3, .7))) {
        continue;
      }
      if (agent.animated) {
        final phase = (time * 24).floor() % 24;
        dynamic.addAll(_poseProjections.putIfAbsent(
            '${agent.profile.id}/${agent.poseKey}/$phase',
            () => _project(OfficeModels.agent(agent, time), frame)));
      } else {
        dynamic.addAll(_project(OfficeModels.agent(agent, time), frame));
      }
    }
    dynamic.sort(_compare);
    var bounds = Rect.zero;
    for (final face in dynamic) {
      bounds = bounds == Rect.zero
          ? face.bounds
          : bounds.expandToInclude(face.bounds);
    }
    final region = bounds.inflate(2).intersect(Offset.zero & size);
    // Redibujar el área animada desde el fondo permite componer el cristal
    // una sola vez y mantener visibles las paredes delante del personaje.
    final occluders = dynamic.isEmpty || region.isEmpty
        ? <_FaceOnScreen>[]
        : _staticFaces.where((face) => face.bounds.overlaps(region)).toList();
    final ordered = <_FaceOnScreen>[];
    var a = 0, b = 0;
    while (a < occluders.length && b < dynamic.length) {
      ordered.add(_compare(occluders[a], dynamic[b]) <= 0
          ? occluders[a++]
          : dynamic[b++]);
    }
    ordered.addAll(occluders.skip(a));
    ordered.addAll(dynamic.skip(b));
    lastFrameTriangles = 0;
    if (dynamic.isNotEmpty && !region.isEmpty) {
      canvas.save();
      canvas.clipRect(region);
      canvas.drawRect(region, Paint()..color = const Color(0xFF152732));
      lastFrameTriangles = _drawFaces(canvas, ordered);
      canvas.restore();
    }
    lastTriangleCount = _staticTriangles +
        dynamic.fold(0, (sum, face) => sum + face.points.length - 2);
    if (selected != null) _selection(canvas, frame, selected);
    _socialEffects(canvas, frame, scene, time, camera.distance);
    _labels(canvas, frame, scene, camera.distance);
  }

  void _socialEffects(Canvas canvas, CameraFrame frame, OfficeScene scene,
      double time, double distance) {
    if (distance > 85) return;
    final seen = <String>{};
    for (final actor in scene.agents) {
      final pair = actor.socialInteraction;
      if (pair == null ||
          pair.phase != PairPhase.active ||
          !seen.add(pair.id)) {
        continue;
      }
      final partner = scene.agents
          .where((a) => a.profile.id == pair.partnerOf(actor.profile.id))
          .firstOrNull;
      if (partner == null) continue;
      final p = frame.project(
          (actor.position + partner.position) * .5 + const V3(0, 3.95, 0));
      if (p == null) continue;
      final center = p.point + Offset(0, math.sin(time * 3) * 3);
      final romantic = pair.kind == SocialInteractionKind.hug ||
          pair.kind == SocialInteractionKind.kiss;
      final color =
          romantic ? const Color(0xFFF3A3C5) : const Color(0xFFB5DBCB);
      if (romantic) {
        canvas.save();
        canvas.translate(center.dx - 9, center.dy - 20);
        final heart = Path()
          ..addPolygon(const [
            Offset(0, 3),
            Offset(3, 0),
            Offset(6, 0),
            Offset(9, 3),
            Offset(12, 0),
            Offset(15, 0),
            Offset(18, 3),
            Offset(18, 7),
            Offset(9, 16),
            Offset(0, 7)
          ], true);
        canvas.drawPath(heart, Paint()..color = color);
        canvas.restore();
      } else {
        for (var i = 0; i < 3; i++) {
          canvas.drawCircle(
              center + Offset((i - 1) * 6, -9), 2, Paint()..color = color);
        }
      }
      final text = _text(pair.kind.label, 9, color);
      final rect = Rect.fromCenter(
          center: center + const Offset(0, 12),
          width: text.width + 16,
          height: 22);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(8)),
          Paint()..color = const Color(0xEB263D49));
      text.paint(canvas, rect.topLeft + const Offset(8, 5));
    }
  }

  int _drawFaces(Canvas canvas, List<_FaceOnScreen> faces) {
    final triangles =
        faces.fold<int>(0, (sum, face) => sum + face.points.length - 2);
    if (triangles == 0) return 0;
    final positions = Float32List(triangles * 6),
        colors = Int32List(triangles * 3);
    var coordinate = 0, vertex = 0;
    void emit(Offset p, int color) {
      positions[coordinate++] = p.dx;
      positions[coordinate++] = p.dy;
      colors[vertex++] = color;
    }

    for (final face in faces) {
      final color = face.color.toARGB32();
      for (var i = 1; i < face.points.length - 1; i++) {
        emit(face.points[0], color);
        emit(face.points[i], color);
        emit(face.points[i + 1], color);
      }
    }
    final vertices =
        Vertices.raw(VertexMode.triangles, positions, colors: colors);
    canvas.drawVertices(vertices, BlendMode.dst, _paint);
    vertices.dispose();
    return triangles;
  }

  void _selection(Canvas canvas, CameraFrame camera, Furniture item) {
    final points = [
      for (final p in item.corners)
        camera.project(p + const V3(0, .1, 0))?.point
    ];
    if (points.any((p) => p == null)) return;
    final path = Path()..addPolygon(points.cast<Offset>(), true);
    canvas.drawPath(path, Paint()..color = const Color(0x224AF0B4));
    canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF8AF5C8)
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke);
    for (final p in points) {
      canvas.drawCircle(p!, 4, Paint()..color = const Color(0xFFC0FFE1));
    }
  }

  TextPainter _text(String value, double fontSize, Color color,
      {FontWeight weight = FontWeight.w500}) {
    final key = '$value/$fontSize/${color.toARGB32()}/${weight.value}';
    return _textCache.putIfAbsent(
        key,
        () => TextPainter(
            text: TextSpan(
                text: value,
                style: TextStyle(
                    fontFamily: 'sans-serif',
                    fontSize: fontSize,
                    fontWeight: weight,
                    height: 1.2,
                    color: color)),
            textDirection: TextDirection.ltr)
          ..layout());
  }

  void _labels(
      Canvas canvas, CameraFrame camera, OfficeScene scene, double distance) {
    final screen = Offset.zero & camera.size;
    if (distance < 75) {
      for (final room in officeRooms) {
        final p = camera.project(V3(room.x + 3.3, 2.9, room.z + .9));
        if (p == null || !screen.contains(p.point)) continue;
        final text =
            _text(room.name.toUpperCase(), 10, const Color(0xFFE5EFE5));
        final rect = Rect.fromCenter(
            center: p.point, width: text.width + 24, height: 27);
        canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(6)),
            Paint()..color = const Color.fromARGB(239, 80, 49, 60));
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH(rect.left + 7, rect.top + 6, 2, 15),
                const Radius.circular(1)),
            Paint()..color = room.accent);
        text.paint(canvas, Offset(rect.left + 14, rect.top + 7));
      }
    }
    agentLabels.clear();
    for (final agent in scene.agents) {
      final detailed = distance < 85;
      final p =
          camera.project(agent.position + V3(0, detailed ? 3.3 : 2.95, 0));
      if (p == null || !screen.inflate(50).contains(p.point)) continue;
      final name = _text(
          agent.profile.name, detailed ? 11 : 9, AgentColors.name,
          weight: FontWeight.w700);
      final role =
          detailed ? _text(agent.profile.role, 8, AgentColors.role) : null;
      final status =
          detailed ? _text(agent.activity, 7, AgentColors.activity) : null;
      final width = math.max(name.width + 30,
          math.max((role?.width ?? 0) + 18, (status?.width ?? 0) + 18));
      final rect = Rect.fromCenter(
          center: p.point, width: width, height: detailed ? 48 : 22);
      agentLabels[agent.profile.id] = rect.inflate(6);
      canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(7)),
          Paint()..color = const Color(0xF02C4A51));
      canvas.drawCircle(
          Offset(rect.left + 9, rect.top + 10),
          2.2,
          Paint()
            ..color = agent.dancing
                ? const Color(0xFFC8A5F4)
                : const Color(0xFF9BD4B9));
      name.paint(canvas, Offset(rect.left + 17, rect.top + 4));
      role?.paint(canvas, Offset(rect.left + 9, rect.top + 20));
      status?.paint(canvas, Offset(rect.left + 9, rect.top + 34));
    }
    final booth = scene.dj;
    if (booth != null && distance < 60) {
      final p = camera.project(booth.position + const V3(0, 3.65, -1.5));
      if (p != null && screen.contains(p.point)) {
        final name = _text(
            'DJ NEXUS  /  ${scene.clubActive ? '120 BPM' : 'EN ESPERA'}',
            9,
            const Color(0xFFE3CFFF));
        final rect = Rect.fromCenter(
            center: p.point, width: name.width + 20, height: 24);
        canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(5)),
            Paint()..color = const Color(0xED342A4D));
        name.paint(canvas, rect.topLeft + const Offset(10, 6));
      }
    }
  }

  void dispose() {
    _staticImage?.dispose();
    _idleMeshes.clear();
    _poseProjections.clear();
    OfficeModels.clearAnimationCache();
    for (final text in _textCache.values) {
      text.dispose();
    }
    _textCache.clear();
  }
}
