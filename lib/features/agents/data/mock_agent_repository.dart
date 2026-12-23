import '../domain/agent_profile.dart';
import '../domain/agent_states.dart';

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
      avatarAsset: 'agent_luna_label.png',
      tileX: 54,
      tileY: 32,
    ),
  ];
}
