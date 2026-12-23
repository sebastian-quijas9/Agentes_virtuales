import '../../agents/domain/agent_profile.dart';
import '../../simulation/application/agent_routine_controller.dart';
import '../../simulation/domain/agent_routine.dart';
import '../domain/agent_relationship.dart';
import '../domain/social_interaction.dart';
import 'pair_interaction_controller.dart';

class SocialSimulationController {
  SocialSimulationController(
      {required Iterable<AgentProfile> agents,
      required this.world,
      required AgentRoutineController routines,
      SocialRandom? random,
      this.config = const SocialConfig()})
      : profiles = {for (final a in agents) a.id: a},
        random = random ?? SeededSocialRandom(8008) {
    for (final agent in profiles.values) {
      _energy[agent.id] = agent.traits.socialEnergy;
    }
    coordinator = PairInteractionController(
        world: world,
        relationshipFor: relationshipFor,
        onHold: routines.holdForSocial,
        onRelease: routines.releaseFromSocial,
        onEnded: _onEnded,
        config: config);
  }
  final Map<String, AgentProfile> profiles;
  final SocialInteractionWorld world;
  final SocialRandom random;
  final SocialConfig config;
  late final PairInteractionController coordinator;
  final Map<String, AgentRelationship> _relationships = {};
  final Map<String, List<SocialEncounterEvent>> _events = {};
  final Map<String, double> _energy = {}, _cooldown = {}, _pairCooldown = {};
  double _seconds = 0, _scan = 0;
  bool _disposed = false;

  double energyFor(String id) => _energy[id] ?? 0;
  List<AgentRelationship> relationshipsFor(String id) =>
      List.unmodifiable(_relationships.values.where((r) => r.involves(id)));
  List<SocialEncounterEvent> eventsFor(String id) =>
      List.unmodifiable(_events[id] ?? []);
  AgentRelationship relationshipFor(String first, String second) =>
      _relationships[AgentRelationship.keyFor(first, second)] ??
      AgentRelationship(firstId: first, secondId: second);

  void loadRelationships(Iterable<AgentRelationship> relationships) {
    if (_disposed) return;
    _relationships.clear();
    for (final relation in relationships) {
      if (profiles.containsKey(relation.firstId) &&
          profiles.containsKey(relation.secondId)) {
        _relationships[relation.key] = relation;
      }
    }
  }

  bool update(double dt, DateTime now) {
    if (_disposed || !dt.isFinite || dt <= 0) return false;
    _seconds += dt;
    var changed = coordinator.update(dt, now);
    final actors = world.socialActors;
    for (final actor in actors) {
      final maximum = profiles[actor.id]!.traits.socialEnergy;
      final pair = coordinator.forAgent(actor.id);
      final delta = pair?.phase == PairPhase.active
          ? -(pair!.kind == SocialInteractionKind.danceTogether ? .006 : .003)
          : actor.activity == RoutineActivity.resting
              ? .008
              : .0015;
      _energy[actor.id] =
          (energyFor(actor.id) + delta * dt).clamp(0.0, maximum);
    }
    _scan += dt;
    if (_scan < config.scanSeconds) return changed;
    _scan = 0;
    final available = actors
        .where((a) =>
            a.available &&
            coordinator.forAgent(a.id) == null &&
            energyFor(a.id) > .2 &&
            (_cooldown[a.id] ?? 0) <= _seconds)
        .toList();
    final candidates = <(SocialActor, SocialActor, double)>[];
    for (var i = 0; i < available.length; i++) {
      for (var j = i + 1; j < available.length; j++) {
        final a = available[i], b = available[j];
        final key = AgentRelationship.keyFor(a.id, b.id);
        if (a.roomId == null ||
            a.roomId != b.roomId ||
            (_pairCooldown[key] ?? 0) > _seconds) {
          continue;
        }
        final rel = relationshipFor(a.id, b.id);
        final compatibility =
            profiles[a.id]!.traits.compatibilityWith(profiles[b.id]!.traits);
        candidates.add((
          a,
          b,
          rel.affinity +
              rel.trust * .3 +
              compatibility * 20 +
              random.nextDouble() * 8
        ));
      }
    }
    candidates.sort((a, b) => b.$3.compareTo(a.$3));
    for (final candidate in candidates) {
      final a = candidate.$1, b = candidate.$2;
      if (coordinator.forAgent(a.id) != null ||
          coordinator.forAgent(b.id) != null ||
          (_cooldown[a.id] ?? 0) > _seconds ||
          (_cooldown[b.id] ?? 0) > _seconds) {
        continue;
      }
      _cooldown[a.id] = _seconds + 12;
      _cooldown[b.id] = _seconds + 12;
      final first = profiles[a.id]!, second = profiles[b.id]!;
      if (random.nextDouble() > first.traits.invitationChance ||
          random.nextDouble() > second.traits.invitationChance) {
        continue;
      }
      final rel = relationshipFor(a.id, b.id);
      final kind = _chooseKind(a, b, rel);
      if (coordinator.tryStart(a.id, b.id, kind, now)) changed = true;
    }
    return changed;
  }

  SocialInteractionKind _chooseKind(
      SocialActor a, SocialActor b, AgentRelationship rel) {
    if (rel.canShowAffection &&
        profiles[a.id]!.traits.romanticism >= .5 &&
        profiles[b.id]!.traits.romanticism >= .5 &&
        random.nextDouble() < config.romanceProbability) {
      return rel.romanticBond && random.nextDouble() < .5
          ? SocialInteractionKind.kiss
          : SocialInteractionKind.hug;
    }
    if (a.roomId == 'club' &&
        energyFor(a.id) > .35 &&
        energyFor(b.id) > .35 &&
        (a.activity == RoutineActivity.dancing ||
            b.activity == RoutineActivity.dancing)) {
      return SocialInteractionKind.danceTogether;
    }
    if (a.roomId == 'cafe') return SocialInteractionKind.coffeeTogether;
    if (a.activity == RoutineActivity.celebrating ||
        b.activity == RoutineActivity.celebrating) {
      return SocialInteractionKind.celebration;
    }
    if (a.activity == RoutineActivity.resting &&
        b.activity == RoutineActivity.resting) {
      return SocialInteractionKind.restTogether;
    }
    return SocialInteractionKind.conversation;
  }

  void _onEnded(
      PairInteraction pair, DateTime now, bool completed, String reason) {
    _cooldown[pair.firstId] = _seconds + config.agentCooldown;
    _cooldown[pair.secondId] = _seconds + config.agentCooldown;
    _pairCooldown[AgentRelationship.keyFor(pair.firstId, pair.secondId)] =
        _seconds + config.pairCooldown;
    if (completed) {
      final rel = relationshipFor(pair.firstId, pair.secondId);
      final first = profiles[rel.firstId]!.traits,
          second = profiles[rel.secondId]!.traits;
      final compatibility = first.compatibilityWith(second);
      _relationships[rel.key] = rel.afterInteraction(
          kind: pair.kind,
          at: now,
          compatibility: compatibility,
          firstRomanticism: first.romanticism,
          secondRomanticism: second.romanticism,
          positive: random.nextDouble() < .35 + compatibility * .6);
    }
    for (final id in [pair.firstId, pair.secondId]) {
      final events = _events.putIfAbsent(id, () => []);
      events.add(SocialEncounterEvent(now, pair.partnerOf(id), pair.kind,
          completed, completed ? '${pair.kind.label} (simulado).' : reason));
      if (events.length > 24) events.removeAt(0);
    }
  }

  void dispose(DateTime now) {
    coordinator.dispose(now);
    _disposed = true;
  }
}
