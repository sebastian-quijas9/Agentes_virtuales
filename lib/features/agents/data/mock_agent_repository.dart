import '../domain/agent_profile.dart';
import '../domain/agent_states.dart';
import '../domain/agent_personality.dart';

/// Datos DEMO. Más adelante se implementará ApiAgentRepository.
class MockAgentRepository implements AgentRepository {
  const MockAgentRepository();

  @override
  Future<List<AgentProfile>> getAgents() async => agents;

  static const agents = <AgentProfile>[
    AgentProfile(
      id: 'atlas',
      name: 'ATLAS',
      role: 'Investigador de tendencias',
      department: 'Investigación',
      homeRoomId: 'research',
      personality: 'Curioso, observador y metódico.',
      traits: AgentPersonality(
          sociability: .42,
          socialEnergy: .55,
          shyness: .55,
          creativity: .73,
          humor: .48,
          romanticism: .24),
      avatarAsset: 'agent_atlas_label.png',
      tileX: 37,
      tileY: 9,
    ),
    AgentProfile(
      id: 'nova',
      name: 'NOVA',
      role: 'Redactora creativa',
      department: 'Redacción',
      homeRoomId: 'writing',
      personality: 'Creativa, sociable y detallista.',
      traits: AgentPersonality(
          sociability: .86,
          socialEnergy: .84,
          shyness: .18,
          creativity: .94,
          humor: .85,
          romanticism: .84),
      avatarAsset: 'agent_nova_label.png',
      tileX: 24.5,
      tileY: 25,
    ),
    AgentProfile(
      id: 'byte',
      name: 'BYTE',
      role: 'Desarrollador web',
      department: 'Desarrollo',
      homeRoomId: 'development',
      personality: 'Práctico, ingenioso y perseverante.',
      traits: AgentPersonality(
          sociability: .58,
          socialEnergy: .62,
          shyness: .38,
          creativity: .83,
          humor: .77,
          romanticism: .43),
      avatarAsset: 'agent_byte_label.png',
      tileX: 39,
      tileY: 23,
    ),
    AgentProfile(
      id: 'echo',
      name: 'ECHO',
      role: 'Especialista QA',
      department: 'QA / Pruebas',
      homeRoomId: 'qa',
      personality: 'Paciente, preciso y muy observador.',
      traits: AgentPersonality(
          sociability: .32,
          socialEnergy: .42,
          shyness: .74,
          creativity: .5,
          humor: .39,
          romanticism: .22),
      avatarAsset: 'agent_echo_label.png',
      tileX: 10,
      tileY: 37,
    ),
    AgentProfile(
      id: 'vision',
      name: 'VISION',
      role: 'Diseñadora editorial',
      department: 'Diseño',
      homeRoomId: 'design',
      personality: 'Comunicativa y creativa.',
      traits: AgentPersonality(
          sociability: .77,
          socialEnergy: .73,
          shyness: .25,
          creativity: .96,
          humor: .70,
          romanticism: .61),
      avatarAsset: 'agent_vision_label.png',
      tileX: 9,
      tileY: 23,
    ),
    AgentProfile(
      id: 'ops',
      name: 'OPS',
      role: 'Ingeniero de operaciones',
      department: 'Operaciones',
      homeRoomId: 'operations',
      personality: 'Organizado y resolutivo.',
      traits: AgentPersonality(
          sociability: .4,
          socialEnergy: .5,
          shyness: .44,
          creativity: .55,
          humor: .62,
          romanticism: .18),
      avatarAsset: 'agent_ops_label.png',
      tileX: 24,
      tileY: 37,
    ),
    AgentProfile(
      id: 'luna',
      name: 'LUNA',
      role: 'Coordinadora de comunidad',
      department: 'Comunidad',
      homeRoomId: 'direction',
      initialShift: ShiftState.freeDay,
      personality: 'Divertida, extrovertida y entusiasta.',
      traits: AgentPersonality(
          sociability: .95,
          socialEnergy: .92,
          shyness: .08,
          creativity: .88,
          humor: .93,
          romanticism: .92),
      avatarAsset: 'agent_luna_label.png',
      tileX: 54,
      tileY: 32,
    ),
  ];
}
