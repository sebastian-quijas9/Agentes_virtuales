import 'dart:math' as math;
import 'dart:typed_data';

import 'geometry.dart';
import 'office_scene.dart';

class _Obstacle {
  _Obstacle(this.x, this.z, this.halfWidth, this.halfDepth,
      {double yaw = 0, this.wall = true, this.furnitureId})
      : cosine = math.cos(yaw),
        sine = math.sin(yaw);
  final double x, z, halfWidth, halfDepth, cosine, sine;
  final bool wall;
  final String? furnitureId;

  bool contains(V3 p) {
    final dx = p.x - x, dz = p.z - z;
    return (dx * cosine - dz * sine).abs() < halfWidth &&
        (dx * sine + dz * cosine).abs() < halfDepth;
  }

  bool blocks(V3 a, V3 b) {
    final dx = a.x - x, dz = a.z - z;
    final mx = b.x - a.x, mz = b.z - a.z;
    final ox = dx * cosine - dz * sine, oz = dx * sine + dz * cosine;
    final vx = mx * cosine - mz * sine, vz = mx * sine + mz * cosine;
    var near = 0.0, far = 1.0;
    for (var axis = 0; axis < 2; axis++) {
      final origin = axis == 0 ? ox : oz;
      final velocity = axis == 0 ? vx : vz;
      final extent = axis == 0 ? halfWidth : halfDepth;
      if (velocity.abs() < 1e-9) {
        if (origin.abs() >= extent) return false;
      } else {
        final first = (-extent - origin) / velocity;
        final second = (extent - origin) / velocity;
        near = math.max(near, math.min(first, second));
        far = math.min(far, math.max(first, second));
        if (near >= far - 1e-9) return false;
      }
    }
    return far > 1e-8 && near < 1 - 1e-8;
  }
}

class _Frontier {
  final List<(int, double)> _items = [];
  bool get isNotEmpty => _items.isNotEmpty;
  void add(int node, double score) {
    final entry = (node, score);
    var i = _items.length;
    _items.add(entry);
    while (i > 0) {
      final parent = (i - 1) ~/ 2;
      if (_items[parent].$2 <= score) break;
      _items[i] = _items[parent];
      i = parent;
    }
    _items[i] = entry;
  }

  int removeFirst() {
    final result = _items.first.$1;
    final last = _items.removeLast();
    if (_items.isEmpty) return result;
    var i = 0;
    while (i * 2 + 1 < _items.length) {
      var child = i * 2 + 1;
      if (child + 1 < _items.length &&
          _items[child + 1].$2 < _items[child].$2) {
        child++;
      }
      if (last.$2 <= _items[child].$2) break;
      _items[i] = _items[child];
      i = child;
    }
    _items[i] = last;
    return result;
  }
}

/// A* sobre una cuadrícula de 50 cm. Los obstáculos se inflan con el radio
/// del personaje y el suavizado vuelve a comprobar todos los segmentos.
class OfficeNavigation {
  OfficeNavigation(this.scene);
  final OfficeScene scene;
  // Al caminar llevan los brazos junto al cuerpo para pasar por los marcos.
  static const radius = .47;
  static const step = .5, columns = 125, rows = 89;
  int _revision = -1;
  final List<_Obstacle> _obstacles = [];
  late Uint8List _blocked;

  OfficeRoom? roomAt(V3 p) =>
      officeRooms.where((r) => r.contains(p.x, p.z)).firstOrNull;

  void _prepare() {
    if (_revision == scene.revision) return;
    _obstacles.clear();
    void rectangle(double x, double z, double w, double d,
        {bool wall = true, double yaw = 0, String? furnitureId}) {
      _obstacles.add(_Obstacle(x, z, w / 2 + radius, d / 2 + radius,
          wall: wall, yaw: yaw, furnitureId: furnitureId));
    }

    for (final door in scene.doors) {
      final room = door.room;
      for (final x in [room.x, room.x + room.width]) {
        if ((x - door.center.x).abs() < .01) {
          final firstEnd = door.center.z - OfficeDoor.width / 2;
          final secondStart = door.center.z + OfficeDoor.width / 2;
          rectangle(x, (room.z + firstEnd) / 2, .14, firstEnd - room.z);
          rectangle(x, (secondStart + room.z + room.depth) / 2, .14,
              room.z + room.depth - secondStart);
        } else {
          rectangle(x, room.z + room.depth / 2, .14, room.depth);
        }
      }
      for (final z in [room.z, room.z + room.depth]) {
        rectangle(room.x + room.width / 2, z, room.width, .14);
      }
      // Espacio de la hoja cuando está completamente abierta hacia el interior.
      rectangle(door.center.x - door.outwardX * (OfficeDoor.width - .12) / 2,
          door.hinge.z, OfficeDoor.width - .12, .08);
    }
    for (final f in scene.furniture) {
      rectangle(f.x, f.z, f.width, f.depth,
          wall: false, yaw: f.yaw, furnitureId: f.id);
    }
    _blocked = Uint8List(columns * rows);
    for (var i = 0; i < _blocked.length; i++) {
      if (!_free(_point(i))) _blocked[i] = 1;
    }
    _revision = scene.revision;
  }

  V3 _point(int index) =>
      V3((index % columns) * step, 0, (index ~/ columns) * step);
  bool _free(V3 p) =>
      p.x >= radius &&
      p.x <= 62 - radius &&
      p.z >= radius &&
      p.z <= 44 - radius &&
      !_obstacles.any((o) => o.contains(p));

  bool _clear(V3 a, V3 b, {bool escape = false}) => !_obstacles
      .any((o) => !(escape && !o.wall && o.contains(a)) && o.blocks(a, b));

  bool segmentClear(V3 a, V3 b,
      {Set<String> ignoreFurnitureIds = const {}, bool allowEscape = false}) {
    _prepare();
    return !_obstacles.any((o) =>
        !ignoreFurnitureIds.contains(o.furnitureId) &&
        !(allowEscape && !o.wall && o.contains(a)) &&
        o.blocks(a, b));
  }

  bool isWalkable(V3 position) {
    _prepare();
    return _free(position);
  }

  int? _nearest(V3 p,
      {bool escape = false, bool Function(V3, V3)? extraClear}) {
    final room = roomAt(p);
    int? best;
    var distance = double.infinity;
    for (var index = 0; index < _blocked.length; index++) {
      if (_blocked[index] != 0) continue;
      final candidate = _point(index);
      if (room != null && !room.contains(candidate.x, candidate.z)) continue;
      if (room == null && roomAt(candidate) != null) continue;
      final delta = candidate - p;
      final squared = delta.dot(delta);
      if (squared >= distance ||
          !_clear(p, candidate, escape: escape) ||
          (extraClear != null && !extraClear(p, candidate))) {
        continue;
      }
      best = index;
      distance = squared;
    }
    return best;
  }

  /// Devuelve null si una puerta está bloqueada; nunca reemplaza la ruta
  /// por un traslado instantáneo ni cruza una pared para alcanzar el destino.
  List<V3>? route(V3 start, V3 destination,
      {List<V3> avoid = const [], double separation = .9}) {
    _prepare();
    bool extraClear(V3 a, V3 b) =>
        avoid.every((p) => clearOfAgent(a, b, p, separation));
    if (avoid.any((p) => (p - destination).length < separation)) return null;
    final source = _nearest(start, escape: true, extraClear: extraClear);
    // Una posición de trabajo puede coincidir con una silla: terminar al lado.
    final goal = _nearest(destination, escape: true, extraClear: extraClear);
    if (source == null || goal == null) return null;
    final costs = Float64List(columns * rows)
      ..fillRange(0, columns * rows, double.infinity);
    final parents = Int32List(columns * rows)..fillRange(0, columns * rows, -1);
    final visited = Uint8List(columns * rows);
    final target = _point(goal);
    final frontier = _Frontier()..add(source, 0);
    costs[source] = 0;
    while (frontier.isNotEmpty) {
      final current = frontier.removeFirst();
      if (visited[current] != 0) continue;
      if (current == goal) {
        final reversed = <V3>[];
        var node = goal;
        while (node != -1) {
          reversed.add(_point(node));
          node = parents[node];
        }
        final raw = reversed.reversed.toList();
        if ((raw.first - start).length > 1e-6) raw.insert(0, start);
        if (_free(destination) &&
            _clear(raw.last, destination) &&
            extraClear(raw.last, destination) &&
            (destination - raw.last).length > 1e-6) {
          raw.add(destination);
        }
        return _smooth(raw, extraClear);
      }
      visited[current] = 1;
      final cx = current % columns, cz = current ~/ columns;
      for (var dz = -1; dz <= 1; dz++) {
        for (var dx = -1; dx <= 1; dx++) {
          if (dx == 0 && dz == 0) continue;
          final x = cx + dx, z = cz + dz;
          if (x < 0 || x >= columns || z < 0 || z >= rows) continue;
          final next = x + z * columns;
          if (_blocked[next] != 0 || visited[next] != 0) continue;
          final from = _point(current), to = _point(next);
          if (!_clear(from, to) || !extraClear(from, to)) continue;
          final cost = costs[current] + (to - from).length;
          if (cost >= costs[next]) continue;
          costs[next] = cost;
          parents[next] = current;
          frontier.add(next, cost + (to - target).length);
        }
      }
    }
    return null;
  }

  /// Barrido de un disco: también permite separarse de un solapamiento inicial.
  static bool clearOfAgent(V3 from, V3 to, V3 other, double separation) {
    final delta = to - from, relative = from - other;
    final squared = delta.dot(delta);
    if (relative.length < separation &&
        relative.dot(delta) >= -1e-9 &&
        (to - other).length > relative.length + 1e-8) {
      return true;
    }
    final t = squared < 1e-12
        ? 0.0
        : (-relative.dot(delta) / squared).clamp(0.0, 1.0);
    return (from + delta * t - other).length >= separation - 1e-7;
  }

  List<V3> _smooth(List<V3> raw, bool Function(V3, V3) extraClear) {
    if (raw.length < 3) return raw;
    final result = <V3>[raw.first];
    var current = 0;
    while (current < raw.length - 1) {
      var farthest = current + 1;
      for (var i = current + 2; i < raw.length; i++) {
        if (_clear(raw[current], raw[i], escape: current == 0) &&
            extraClear(raw[current], raw[i])) {
          farthest = i;
        }
      }
      result.add(raw[farthest]);
      current = farthest;
    }
    return result;
  }
}
