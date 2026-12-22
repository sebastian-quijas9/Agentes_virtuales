/// Modelo de dominio independiente de Flame y de la fuente de datos.
class AgentProfile {
  const AgentProfile({
    required this.id,
    required this.name,
    required this.role,
    required this.department,
    required this.workState,
    required this.socialState,
    required this.currentTask,
    required this.personality,
    required this.avatarAsset,
    required this.tileX,
    required this.tileY,
    required this.recentActivity,
  });

  final String id;
  final String name;
  final String role;
  final String department;
  final String workState;
  final String socialState;
  final String currentTask;
  final String personality;
  final String avatarAsset;
  final double tileX;
  final double tileY;
  final List<String> recentActivity;
}

abstract class AgentRepository {
  Future<List<AgentProfile>> getAgents();
}
