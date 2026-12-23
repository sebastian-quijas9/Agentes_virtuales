enum SocialInteractionKind {
  conversation,
  coffeeTogether,
  restTogether,
  danceTogether,
  celebration,
  hug,
  kiss;

  bool get isRomantic => this == hug || this == kiss;
  String get label => switch (this) {
        conversation => 'Conversando',
        coffeeTogether => 'Compartiendo café',
        restTogether => 'Descansando juntos',
        danceTogether => 'Bailando juntos',
        celebration => 'Celebrando juntos',
        hug => 'Abrazo',
        kiss => 'Beso breve',
      };
  double get durationSeconds => switch (this) {
        hug => 3,
        kiss => 2,
        celebration => 12,
        danceTogether => 24,
        restTogether => 22,
        coffeeTogether => 20,
        conversation => 18,
      };
}

class RelationshipEvent {
  const RelationshipEvent(
      {required this.at,
      required this.message,
      this.kind,
      this.completed = true});
  final DateTime at;
  final String message;
  final SocialInteractionKind? kind;
  final bool completed;
}

/// Snapshot canónico de un vínculo. Los intereses son direccionales.
class AgentRelationship {
  AgentRelationship(
      {required String firstId,
      required String secondId,
      this.affinity = 12,
      this.trust = 8,
      this.friendship = 0,
      double interestFromFirst = 0,
      double interestFromSecond = 0,
      this.romanticBond = false,
      this.completedInteractions = 0,
      Iterable<RelationshipEvent> events = const []})
      : firstId = firstId.compareTo(secondId) < 0 ? firstId : secondId,
        secondId = firstId.compareTo(secondId) < 0 ? secondId : firstId,
        interestFromFirst = firstId.compareTo(secondId) < 0
            ? interestFromFirst
            : interestFromSecond,
        interestFromSecond = firstId.compareTo(secondId) < 0
            ? interestFromSecond
            : interestFromFirst,
        events = List.unmodifiable(events) {
    if (firstId.isEmpty ||
        secondId.isEmpty ||
        firstId == secondId ||
        completedInteractions < 0 ||
        [affinity, trust, friendship, interestFromFirst, interestFromSecond]
            .any((v) => !v.isFinite || v < 0 || v > 100)) {
      throw ArgumentError(
          'El vínculo necesita dos agentes diferentes y valores entre 0 y 100.');
    }
    if (romanticBond && !canShowAffection) {
      throw ArgumentError('Un vínculo romántico requiere interés mutuo.');
    }
  }
  final String firstId, secondId;
  final double affinity,
      trust,
      friendship,
      interestFromFirst,
      interestFromSecond;
  final bool romanticBond;
  final int completedInteractions;
  final List<RelationshipEvent> events;
  static String keyFor(String a, String b) =>
      a.compareTo(b) < 0 ? '$a/$b' : '$b/$a';
  String get key => keyFor(firstId, secondId);
  bool involves(String id) => id == firstId || id == secondId;
  String other(String id) {
    if (!involves(id)) throw ArgumentError.value(id, 'agentId');
    return id == firstId ? secondId : firstId;
  }

  double interestFrom(String id) {
    other(id);
    return id == firstId ? interestFromFirst : interestFromSecond;
  }

  bool get isFriend =>
      friendship >= 50 && trust >= 45 && completedInteractions >= 3;
  bool get hasMutualInterest =>
      interestFromFirst >= 65 && interestFromSecond >= 65;
  bool get canShowAffection =>
      hasMutualInterest &&
      trust >= 60 &&
      friendship >= 55 &&
      completedInteractions >= 4;

  AgentRelationship afterInteraction(
      {required SocialInteractionKind kind,
      required DateTime at,
      required double compatibility,
      required double firstRomanticism,
      required double secondRomanticism,
      required bool positive}) {
    if (kind.isRomantic && !canShowAffection) {
      throw StateError('No hay interés romántico mutuo suficiente.');
    }
    if ([compatibility, firstRomanticism, secondRomanticism]
        .any((v) => !v.isFinite || v < 0 || v > 1)) {
      throw ArgumentError('Valores normalizados inválidos.');
    }
    double bounded(double v) => v.clamp(0.0, 100.0);
    final warmth = positive ? 1 + compatibility * 2 : -.8;
    final newTrust = bounded(trust + (positive ? 1.5 : -1));
    final newFriendship =
        bounded(friendship + (positive ? .8 + compatibility * 1.5 : -.5));
    double interest(double old, double romanticism) => bounded(old +
        (positive &&
                newTrust >= 45 &&
                newFriendship >= 35 &&
                compatibility >= .65 &&
                romanticism >= .5
            ? romanticism * .9
            : 0));
    final newFirstInterest = interest(interestFromFirst, firstRomanticism);
    final newSecondInterest = interest(interestFromSecond, secondRomanticism);
    final stillMutual = newFirstInterest >= 65 &&
        newSecondInterest >= 65 &&
        newTrust >= 60 &&
        newFriendship >= 55 &&
        completedInteractions + 1 >= 4;
    final nextEvents = [
      ...events,
      RelationshipEvent(
          at: at,
          kind: kind,
          message: positive
              ? '${kind.label}: encuentro agradable (simulado).'
              : '${kind.label}: no encontraron mucha sintonía (simulado).')
    ];
    return AgentRelationship(
        firstId: firstId,
        secondId: secondId,
        affinity: bounded(affinity + warmth),
        trust: newTrust,
        friendship: newFriendship,
        interestFromFirst: newFirstInterest,
        interestFromSecond: newSecondInterest,
        romanticBond:
            stillMutual && (romanticBond || (positive && kind.isRomantic)),
        completedInteractions: completedInteractions + 1,
        events: nextEvents
            .skip(nextEvents.length > 24 ? nextEvents.length - 24 : 0));
  }
}

abstract interface class AgentRelationshipRepository {
  Future<List<AgentRelationship>> getRelationships();
}
