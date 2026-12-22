import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_lab/features/agents/data/mock_agent_repository.dart';

void main() {
  test('La oficina demo incluye los agentes y sus estados separados', () async {
    final agents = await const MockAgentRepository().getAgents();
    expect(agents.length, 7);
    final atlas = agents.firstWhere((a) => a.id == 'atlas');
    expect(atlas.department, 'Investigación');
    expect(atlas.workState, isNotEmpty);
    expect(atlas.socialState, isNotEmpty);
    expect(atlas.currentTask, isNotEmpty);
  });
}
