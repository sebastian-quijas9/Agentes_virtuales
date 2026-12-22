import '../domain/agent_profile.dart';

/// Datos DEMO. Más adelante se implementará ApiAgentRepository.
class MockAgentRepository implements AgentRepository {
  const MockAgentRepository();

  @override
  Future<List<AgentProfile>> getAgents() async => agents;

  static const agents = <AgentProfile>[
    AgentProfile(
      id: 'atlas', name: 'ATLAS', role: 'Investigador de tendencias',
      department: 'Investigación', workState: 'INVESTIGANDO',
      socialState: 'CONCENTRADO',
      currentTask: 'Analizar tendencias y noticias de inteligencia artificial',
      personality: 'Curioso, observador y metódico.',
      avatarAsset: 'agent_atlas_label.png', tileX: 37, tileY: 9,
      recentActivity: ['Buscó fuentes de IA', 'Organizó temas candidatos'],
    ),
    AgentProfile(
      id: 'nova', name: 'NOVA', role: 'Diseñadora visual',
      department: 'Diseño', workState: 'DISEÑANDO',
      socialState: 'TRANQUILA',
      currentTask: 'Proponer una identidad visual para NEXUS MEDIA',
      personality: 'Creativa, sociable y detallista.',
      avatarAsset: 'agent_nova_label.png', tileX: 9, tileY: 23,
      recentActivity: ['Creó un tablero de referencias', 'Probó dos paletas de color'],
    ),
    AgentProfile(
      id: 'byte', name: 'BYTE', role: 'Desarrollador web',
      department: 'Desarrollo', workState: 'PROGRAMANDO',
      socialState: 'CAFÉ PENDIENTE',
      currentTask: 'Preparar el prototipo del cotizador genérico',
      personality: 'Práctico, ingenioso y perseverante.',
      avatarAsset: 'agent_byte_label.png', tileX: 39, tileY: 23,
      recentActivity: ['Organizó componentes web', 'Revisó tareas de implementación'],
    ),
    AgentProfile(
      id: 'echo', name: 'ECHO', role: 'Especialista QA',
      department: 'QA / Pruebas', workState: 'PROBANDO',
      socialState: 'CONCENTRADO',
      currentTask: 'Revisar escenarios de prueba de la oficina',
      personality: 'Paciente, preciso y muy observador.',
      avatarAsset: 'agent_echo_label.png', tileX: 10, tileY: 37,
      recentActivity: ['Preparó casos de prueba', 'Revisó incidencias'],
    ),
    AgentProfile(
      id: 'vision', name: 'VISION', role: 'Editora de contenidos',
      department: 'Redacción', workState: 'REDACTANDO',
      socialState: 'MOTIVADA',
      currentTask: 'Estructurar el primer artículo del portal',
      personality: 'Comunicativa y creativa.',
      avatarAsset: 'agent_vision_label.png', tileX: 23, tileY: 23,
      recentActivity: ['Preparó una pauta editorial', 'Revisó el tono de redacción'],
    ),
    AgentProfile(
      id: 'ops', name: 'OPS', role: 'Ingeniero de operaciones',
      department: 'Operaciones', workState: 'MONITOREANDO',
      socialState: 'TRANQUILO',
      currentTask: 'Definir una pipeline de despliegue segura',
      personality: 'Organizado y resolutivo.',
      avatarAsset: 'agent_ops_label.png', tileX: 24, tileY: 37,
      recentActivity: ['Configuró un flujo de CI ficticio', 'Documentó despliegues'],
    ),
    AgentProfile(
      id: 'luna', name: 'LUNA', role: 'Coordinadora de comunidad',
      department: 'NEXUS Club', workState: 'DÍA LIBRE',
      socialState: 'BAILANDO',
      currentTask: 'Sin tarea laboral activa',
      personality: 'Divertida, extrovertida y entusiasta.',
      avatarAsset: 'agent_luna_label.png', tileX: 54, tileY: 32,
      recentActivity: ['Terminó su turno', 'Se fue al NEXUS Club'],
    ),
  ];
}
