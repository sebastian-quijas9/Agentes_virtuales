import '../domain/agent_relationship.dart';
import '../domain/social_interaction.dart';

class _Pair {
  _Pair(this.id, this.first, this.second, this.kind, this.space);
  final String id, first, second;
  final SocialInteractionKind kind;
  final SocialSpaceLease space;
  PairPhase phase = PairPhase.gathering;
  double elapsed = 0;
  PairInteraction get snapshot => PairInteraction(
      id: id,
      firstId: first,
      secondId: second,
      kind: kind,
      space: space,
      phase: phase,
      elapsed: elapsed);
}

/// Exclusión mutua y ciclo de vida de dos participantes, sin tipos de Flame.
class PairInteractionController {
  PairInteractionController(
      {required this.world,
      required this.relationshipFor,
      required this.onHold,
      required this.onRelease,
      required this.onEnded,
      this.config = const SocialConfig()});
  final SocialInteractionWorld world;
  final AgentRelationship Function(String, String) relationshipFor;
  final void Function(Iterable<String>) onHold, onRelease;
  final void Function(PairInteraction, DateTime, bool, String) onEnded;
  final SocialConfig config;
  final Map<String, _Pair> _pairs = {};
  final Map<String, String> _participants = {};
  int _sequence = 0;
  bool _disposed = false;

  List<PairInteraction> get interactions =>
      List.unmodifiable(_pairs.values.map((p) => p.snapshot));
  PairInteraction? forAgent(String id) => _pairs[_participants[id]]?.snapshot;

  bool tryStart(
      String first, String second, SocialInteractionKind kind, DateTime now) {
    if (_disposed ||
        first == second ||
        _participants.containsKey(first) ||
        _participants.containsKey(second) ||
        _pairs.length >= config.maxConcurrentPairs) {
      return false;
    }
    final actors = {for (final actor in world.socialActors) actor.id: actor};
    if (actors[first]?.available != true ||
        actors[second]?.available != true ||
        actors[first]!.roomId == null ||
        actors[first]!.roomId != actors[second]!.roomId) {
      return false;
    }
    if (kind.isRomantic && !relationshipFor(first, second).canShowAffection) {
      return false;
    }
    final id = 'social-${_sequence++}';
    final space = world.reservePair(id, first, second, kind);
    if (space == null) return false;
    final pair = _Pair(id, first, second, kind, space);
    _pairs[id] = pair;
    _participants[first] = id;
    _participants[second] = id;
    onHold([first, second]);
    return true;
  }

  bool update(double dt, DateTime now) {
    if (_disposed || !dt.isFinite || dt < 0) return false;
    var changed = false;
    for (final pair in _pairs.values.toList()) {
      final snapshot = pair.snapshot;
      if (!world.isValid(snapshot) ||
          (pair.kind.isRomantic &&
              !relationshipFor(pair.first, pair.second).canShowAffection)) {
        _finish(pair, now, false,
            'Cambió la disponibilidad de uno de los participantes.');
        changed = true;
        continue;
      }
      pair.elapsed += dt;
      if (pair.phase == PairPhase.gathering) {
        if (world.isReady(snapshot)) {
          pair.phase = PairPhase.active;
          pair.elapsed = 0;
          world.faceEachOther(pair.snapshot);
          changed = true;
        } else if (pair.elapsed >= config.gatherTimeout) {
          _finish(pair, now, false, 'No pudieron reunirse a tiempo.');
          changed = true;
        }
      } else if (!world.isReady(snapshot)) {
        _finish(pair, now, false, 'El encuentro se interrumpió.');
        changed = true;
      } else if (pair.elapsed >= pair.kind.durationSeconds) {
        _finish(pair, now, true, 'Encuentro completado.');
        changed = true;
      } else {
        world.faceEachOther(pair.snapshot);
      }
    }
    return changed;
  }

  void _finish(_Pair pair, DateTime now, bool completed, String reason) {
    _pairs.remove(pair.id);
    _participants.remove(pair.first);
    _participants.remove(pair.second);
    try {
      world.releasePair(pair.snapshot);
    } finally {
      onRelease([pair.first, pair.second]);
    }
    onEnded(pair.snapshot, now, completed, reason);
  }

  bool cancelForAgent(String id, DateTime now,
      {String reason = 'Cancelado manualmente.'}) {
    final pair = _pairs[_participants[id]];
    if (pair == null) return false;
    _finish(pair, now, false, reason);
    return true;
  }

  void cancelAll(DateTime now, {String reason = 'Simulación en pausa.'}) {
    for (final pair in _pairs.values.toList()) {
      _finish(pair, now, false, reason);
    }
  }

  void dispose(DateTime now) {
    cancelAll(now, reason: 'Sesión finalizada.');
    _disposed = true;
  }
}
