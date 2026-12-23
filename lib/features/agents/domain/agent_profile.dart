import 'agent_states.dart';
import 'agent_personality.dart';

/// Identidad y configuración inicial. Los estados vivos están en sus controladores.
class AgentProfile {
  const AgentProfile({
    required this.id,
    required this.name,
    required this.role,
    required this.department,
    required this.homeRoomId,
    this.initialShift = ShiftState.onDuty,
    required this.personality,
    this.traits = const AgentPersonality(),
    required this.avatarAsset,
    required this.tileX,
    required this.tileY,
  });

  final String id;
  final String name;
  final String role;
  final String department;
  final String homeRoomId;
  final ShiftState initialShift;
  final String personality;
  final AgentPersonality traits;
  final String avatarAsset;
  final double tileX;
  final double tileY;
}

abstract class AgentRepository {
  Future<List<AgentProfile>> getAgents();
}
