import 'dart:math' as math;
import 'dart:ui';

/// Coordenadas reales: X y Z sobre el suelo; Y es la altura.
class V3 {
  const V3(this.x, this.y, this.z);
  static const zero = V3(0, 0, 0);
  final double x;
  final double y;
  final double z;
  V3 operator +(V3 b) => V3(x + b.x, y + b.y, z + b.z);
  V3 operator -(V3 b) => V3(x - b.x, y - b.y, z - b.z);
  V3 operator *(double t) => V3(x * t, y * t, z * t);
  double dot(V3 b) => x * b.x + y * b.y + z * b.z;
  V3 cross(V3 b) => V3(y * b.z - z * b.y, z * b.x - x * b.z, x * b.y - y * b.x);
  double get length => math.sqrt(dot(this));
  V3 get normalized => length < 1e-9 ? zero : this * (1 / length);
  V3 rotatedY(double angle) {
    final c = math.cos(angle), s = math.sin(angle);
    return V3(x * c + z * s, y, z * c - x * s);
  }
}

class Ray3 {
  const Ray3(this.origin, this.direction);
  final V3 origin;
  final V3 direction;

  /// Intersección de semirrecta y caja; también funciona con rayos paralelos.
  double? box(V3 minimum, V3 maximum) {
    var near = 0.0, far = double.infinity;
    final origins = [origin.x, origin.y, origin.z];
    final directions = [direction.x, direction.y, direction.z];
    final mins = [minimum.x, minimum.y, minimum.z];
    final maxs = [maximum.x, maximum.y, maximum.z];
    for (var axis = 0; axis < 3; axis++) {
      if (directions[axis].abs() < 1e-9) {
        if (origins[axis] < mins[axis] || origins[axis] > maxs[axis]) {
          return null;
        }
        continue;
      }
      final a = (mins[axis] - origins[axis]) / directions[axis];
      final b = (maxs[axis] - origins[axis]) / directions[axis];
      near = math.max(near, math.min(a, b));
      far = math.min(far, math.max(a, b));
      if (near > far) return null;
    }
    return far < 0 ? null : near;
  }
}

class Projected3 {
  const Projected3(this.point, this.depth, this.scale);
  final Offset point;
  final double depth;
  final double scale;
}

class OrbitCamera {
  V3 target = const V3(25, .4, 22);
  double yaw = .78;
  double pitch = .76;
  double distance = 29;
  static const minDistance = 8.0, maxDistance = 105.0;

  void orbit(Offset delta) {
    yaw = (yaw - delta.dx * .008) % (math.pi * 2);
    pitch = (pitch + delta.dy * .005).clamp(.30, 1.43);
  }

  CameraFrame frame(Size size) => CameraFrame(this, size);

  /// Calcula la menor distancia que encuadra todos los extremos del escenario.
  void fitBounds(V3 minimum, V3 maximum, Size size, {Rect? available}) {
    if (size.isEmpty) return;
    target = (minimum + maximum) * .5;
    final view = frame(size);
    final center = Offset(size.width / 2, size.height / 2);
    final region = available != null &&
            available.contains(center) &&
            available.left < center.dx &&
            available.top < center.dy
        ? available
        : Offset.zero & size;
    final left = (center.dx - region.left) / view.focal;
    final right = (region.right - center.dx) / view.focal;
    final top = (center.dy - region.top) / view.focal;
    final bottom = (region.bottom - center.dy) / view.focal;
    var requiredDistance = minDistance;
    for (final x in [minimum.x, maximum.x]) {
      for (final y in [minimum.y, maximum.y]) {
        for (final z in [minimum.z, maximum.z]) {
          final relative = V3(x, y, z) - target;
          final horizontal = relative.dot(view.right);
          final vertical = relative.dot(view.up);
          final depth = relative.dot(view.forward);
          requiredDistance = math.max(
              requiredDistance,
              math.max(
                      horizontal >= 0 ? horizontal / right : -horizontal / left,
                      vertical >= 0 ? vertical / top : -vertical / bottom) -
                  depth);
          requiredDistance = math.max(requiredDistance, .3 - depth);
        }
      }
    }
    distance = requiredDistance * 1.02;
  }

  void pan(Offset from, Offset to, Size size) {
    if (size.isEmpty) return;
    final delta = to - from;
    if (!delta.dx.isFinite || !delta.dy.isFinite) return;
    final view = frame(size);
    final unitsPerPixel = distance / view.focal;
    final groundForward = V3(-math.sin(yaw), 0, -math.cos(yaw));
    // El desplazamiento sigue los ejes de la vista y el nivel de zoom.
    // Acotar la inclinación evita la aceleración cerca del horizonte.
    final movement = view.right * (-delta.dx * unitsPerPixel) +
        groundForward *
            (delta.dy * unitsPerPixel / math.max(.35, math.sin(pitch)));
    target = V3((target.x + movement.x).clamp(0, 62), target.y,
        (target.z + movement.z).clamp(0, 44));
  }
}

class CameraFrame {
  CameraFrame(OrbitCamera camera, this.size) {
    eye = camera.target +
        V3(
                math.sin(camera.yaw) * math.cos(camera.pitch),
                math.sin(camera.pitch),
                math.cos(camera.yaw) * math.cos(camera.pitch)) *
            camera.distance;
    forward = (camera.target - eye).normalized;
    right = forward.cross(const V3(0, 1, 0)).normalized;
    up = right.cross(forward).normalized;
    focal = math.max(1, size.height) / (2 * math.tan(math.pi / 7.2));
  }
  final Size size;
  late final V3 eye, forward, right, up;
  late final double focal;

  Projected3? project(V3 position) {
    final local = position - eye;
    final depth = local.dot(forward);
    if (depth < .25) return null;
    final scale = focal / depth;
    return Projected3(
        Offset(size.width / 2 + local.dot(right) * scale,
            size.height / 2 - local.dot(up) * scale),
        depth,
        scale);
  }

  Ray3 ray(Offset point) => Ray3(
      eye,
      (forward +
              right * ((point.dx - size.width / 2) / focal) +
              up * ((size.height / 2 - point.dy) / focal))
          .normalized);

  V3? onGround(Offset point) {
    final r = ray(point);
    if (r.direction.y >= -1e-7) return null;
    return r.origin + r.direction * (-r.origin.y / r.direction.y);
  }
}
