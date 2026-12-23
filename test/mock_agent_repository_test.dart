import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_lab/features/agents/data/mock_agent_repository.dart';
import 'package:nexus_lab/features/agents/domain/agent_states.dart';

void main() {
  test(
      'La oficina demo conserva identidades y turnos, sin guardar tareas en el perfil',
      () async {
    final agents = await const MockAgentRepository().getAgents();
    expect(agents.length, 7);
    final atlas = agents.firstWhere((a) => a.id == 'atlas');
    expect(atlas.department, 'Investigación');
    expect(atlas.homeRoomId, 'research');
    expect(atlas.initialShift, ShiftState.onDuty);
    expect(agents.firstWhere((a) => a.id == 'luna').initialShift,
        ShiftState.freeDay);
  });
}
