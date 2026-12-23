import 'dart:math';
import '../../simulation/domain/agent_routine.dart';
import 'agent_relationship.dart';

enum PairPhase { gathering, active }

class SocialEncounterEvent {
  const SocialEncounterEvent(
      this.at, this.partnerId, this.kind, this.completed, this.message);
  final DateTime at;
  final String partnerId, message;
  final SocialInteractionKind kind;
  final bool completed;
}

class SocialActor {
  const SocialActor(
      {required this.id,
      required this.roomId,
      required this.available,
      required this.activity});
  final String id;
  final String? roomId;
  final bool available;
  final RoutineActivity activity;
}

class SocialSpaceLease {
  const SocialSpaceLease(this.id, this.roomId);
  final String id, roomId;
}

class PairInteraction {
  const PairInteraction(
      {required this.id,
      required this.firstId,
      required this.secondId,
      required this.kind,
      required this.space,
      required this.phase,
      this.elapsed = 0});
  final String id, firstId, secondId;
  final SocialInteractionKind kind;
  final SocialSpaceLease space;
  final PairPhase phase;
  final double elapsed;
  String partnerOf(String id) {
    if (id != firstId && id != secondId) {
      throw ArgumentError.value(id, 'agentId');
    }
    return id == firstId ? secondId : firstId;
  }
}

abstract interface class SocialInteractionWorld {
  List<SocialActor> get socialActors;
  SocialSpaceLease? reservePair(
      String id, String first, String second, SocialInteractionKind kind);
  bool isValid(PairInteraction pair);
  bool isReady(PairInteraction pair);
  void faceEachOther(PairInteraction pair);
  void releasePair(PairInteraction pair);
}

abstract interface class SocialRandom {
  double nextDouble();
}

class SeededSocialRandom implements SocialRandom {
  SeededSocialRandom(int seed) : _random = Random(seed);
  final Random _random;
  @override
  double nextDouble() => _random.nextDouble();
}

class SocialConfig {
  const SocialConfig(
      {this.scanSeconds = 6,
      this.agentCooldown = 55,
      this.pairCooldown = 100,
      this.gatherTimeout = 28,
      this.romanceProbability = .45,
      this.maxConcurrentPairs = 2})
      : assert(scanSeconds > 0),
        assert(agentCooldown >= 0),
        assert(pairCooldown >= 0),
        assert(gatherTimeout > 0),
        assert(romanceProbability >= 0 && romanceProbability <= 1),
        assert(maxConcurrentPairs > 0);
  final double scanSeconds,
      agentCooldown,
      pairCooldown,
      gatherTimeout,
      romanceProbability;
  final int maxConcurrentPairs;
}
