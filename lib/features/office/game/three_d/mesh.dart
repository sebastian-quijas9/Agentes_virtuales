import 'dart:math' as math;
import 'dart:ui';

import 'geometry.dart';

Color tint(Color color, double light) => Color.from(
    alpha: color.a,
    red: (color.r * light).clamp(0, 1),
    green: (color.g * light).clamp(0, 1),
    blue: (color.b * light).clamp(0, 1));

class Face3 {
  Face3(this.points, this.color,
      {this.layer = 0,
      this.emissive = false,
      this.doubleSided = false,
      V3? normal}) {
    center = points.reduce((a, b) => a + b) * (1 / points.length);
    this.normal = normal ??
        (points[1] - points[0]).cross(points[2] - points[0]).normalized;
  }
  final List<V3> points;
  final Color color;
  final int layer;
  final bool emissive, doubleSided;
  late final V3 center, normal;
}

typedef Mesh3 = List<Face3>;

class MeshBuilder {
  final Mesh3 faces = [];
  int layer = 0;
  void polygon(List<V3> points, Color color,
      {bool emissive = false, bool doubleSided = false, V3? normal}) {
    faces.add(Face3(points, color,
        layer: layer,
        emissive: emissive,
        doubleSided: doubleSided,
        normal: normal));
  }

  void add(Mesh3 mesh, V3 origin, [double yaw = 0]) {
    final cosine = math.cos(yaw), sine = math.sin(yaw);
    V3 rotate(V3 p) =>
        V3(p.x * cosine + p.z * sine, p.y, p.z * cosine - p.x * sine);
    for (final face in mesh) {
      faces.add(Face3(
          [for (final p in face.points) rotate(p) + origin], face.color,
          layer: face.layer,
          emissive: face.emissive,
          doubleSided: face.doubleSided,
          normal: rotate(face.normal)));
    }
  }

  void plane(double x, double z, double w, double d, Color color,
      {double y = .02, bool glow = false}) {
    polygon([
      V3(x, y, z),
      V3(x, y, z + d),
      V3(x + w, y, z + d),
      V3(x + w, y, z)
    ], color, emissive: glow);
  }

  void box(V3 c, double w, double h, double d, Color color,
      {bool glow = false}) {
    final x = c.x - w / 2, y = c.y - h / 2, z = c.z - d / 2;
    final a = V3(x, y, z),
        b = V3(x + w, y, z),
        cc = V3(x + w, y, z + d),
        e = V3(x, y, z + d);
    final at = a + V3(0, h, 0),
        bt = b + V3(0, h, 0),
        ct = cc + V3(0, h, 0),
        et = e + V3(0, h, 0);
    polygon([at, et, ct, bt], tint(color, 1.06), emissive: glow);
    polygon([b, bt, ct, cc], color, emissive: glow);
    polygon([cc, ct, et, e], color, emissive: glow);
    polygon([e, et, at, a], color, emissive: glow);
    polygon([a, at, bt, b], color, emissive: glow);
    polygon([a, b, cc, e], tint(color, .8), emissive: glow);
  }

  void roundedBox(V3 c, double w, double h, double d, Color color,
      {double bevel = .12}) {
    final xx = w / 2, zz = d / 2, r = math.min(bevel, math.min(xx, zz));
    final ring = [
      V3(-xx + r, 0, -zz),
      V3(xx - r, 0, -zz),
      V3(xx, 0, -zz + r),
      V3(xx, 0, zz - r),
      V3(xx - r, 0, zz),
      V3(-xx + r, 0, zz),
      V3(-xx, 0, zz - r),
      V3(-xx, 0, -zz + r)
    ];
    final top = [for (final p in ring) p + c + V3(0, h / 2, 0)];
    final bottom = [for (final p in ring) p + c - V3(0, h / 2, 0)];
    polygon(top.reversed.toList(), tint(color, 1.06),
        normal: const V3(0, 1, 0));
    polygon(bottom, color, normal: const V3(0, -1, 0));
    for (var i = 0; i < ring.length; i++) {
      final j = (i + 1) % ring.length;
      polygon([bottom[i], bottom[j], top[j], top[i]], color,
          normal:
              V3((ring[i].x + ring[j].x) / 2, 0, (ring[i].z + ring[j].z) / 2)
                  .normalized);
    }
  }

  void cylinder(V3 c, double radius, double height, Color color,
          {int sides = 10}) =>
      rod(c - V3(0, height / 2, 0), c + V3(0, height / 2, 0), radius, color,
          sides: sides);

  void rod(V3 from, V3 to, double radius, Color color, {int sides = 7}) {
    final direction = (to - from).normalized;
    final helper =
        direction.y.abs() > .9 ? const V3(1, 0, 0) : const V3(0, 1, 0);
    final u = direction.cross(helper).normalized,
        v = direction.cross(u).normalized;
    final offsets = [
      for (var i = 0; i < sides; i++)
        (u * math.cos(i * math.pi * 2 / sides) +
                v * math.sin(i * math.pi * 2 / sides)) *
            radius
    ];
    polygon([for (final p in offsets) to + p], tint(color, 1.08),
        normal: direction);
    polygon([for (final p in offsets) from + p], color, normal: direction * -1);
    for (var i = 0; i < sides; i++) {
      final j = (i + 1) % sides;
      polygon([
        from + offsets[i],
        from + offsets[j],
        to + offsets[j],
        to + offsets[i]
      ], color, normal: (offsets[i] + offsets[j]).normalized);
    }
  }

  void sphere(V3 center, V3 radius, Color color,
      {int segments = 9,
      int rings = 5,
      double end = math.pi,
      bool glow = false}) {
    V3 p(double theta, double phi) =>
        center +
        V3(
            radius.x * math.sin(theta) * math.cos(phi),
            radius.y * math.cos(theta),
            radius.z * math.sin(theta) * math.sin(phi));
    for (var row = 0; row < rings; row++) {
      final a = row * end / rings, b = (row + 1) * end / rings;
      for (var col = 0; col < segments; col++) {
        final c = col * math.pi * 2 / segments,
            d = (col + 1) * math.pi * 2 / segments;
        final points = [p(a, c), p(a, d), p(b, d), p(b, c)];
        final middle = p((a + b) / 2, (c + d) / 2);
        polygon(points, color,
            normal: (middle - center).normalized, emissive: glow);
      }
    }
  }

  void disc(V3 center, double rx, double rz, Color color,
      {bool glow = false, int sides = 16}) {
    polygon([
      for (var i = 0; i < sides; i++)
        center +
            V3(rx * math.cos(i * math.pi * 2 / sides), 0,
                rz * math.sin(i * math.pi * 2 / sides))
    ], color, normal: const V3(0, 1, 0), emissive: glow);
  }
}
