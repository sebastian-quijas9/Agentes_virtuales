import '../domain/agent_relationship.dart';

class MockRelationshipRepository implements AgentRelationshipRepository {
  const MockRelationshipRepository();
  @override
  Future<List<AgentRelationship>> getRelationships() async =>
      seedRelationships();

  static List<AgentRelationship> seedRelationships() {
    final at = DateTime(2026, 1, 5, 9, 50);
    return [
      AgentRelationship(
          firstId: 'nova',
          secondId: 'luna',
          affinity: 76,
          trust: 74,
          friendship: 70,
          interestFromFirst: 72,
          interestFromSecond: 71,
          completedInteractions: 5,
          events: [
            RelationshipEvent(
                at: at,
                message:
                    'Historia Mock: NOVA y LUNA ya se conocen y comparten interés mutuo.')
          ]),
      AgentRelationship(
          firstId: 'byte',
          secondId: 'ops',
          affinity: 60,
          trust: 57,
          friendship: 53,
          completedInteractions: 4,
          events: [
            RelationshipEvent(
                at: at,
                message:
                    'Historia Mock: amistad por proyectos anteriores ficticios.')
          ]),
      AgentRelationship(
          firstId: 'atlas',
          secondId: 'echo',
          affinity: 51,
          trust: 48,
          friendship: 43,
          completedInteractions: 3,
          events: [
            RelationshipEvent(
                at: at,
                message: 'Historia Mock: compañeros que empiezan a conocerse.')
          ]),
    ];
  }
}
