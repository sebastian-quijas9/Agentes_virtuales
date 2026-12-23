import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_lab/features/agents/data/mock_agent_repository.dart';
import 'package:nexus_lab/features/social/data/mock_relationship_repository.dart';
import 'package:nexus_lab/features/social/domain/agent_relationship.dart';
import 'package:nexus_lab/features/social/domain/social_interaction.dart';
import 'package:nexus_lab/features/social/presentation/agent_relationships_section.dart';

void main() {
  testWidgets(
      'La sección distingue intereses mutuos, muestra historia y cancela encuentros',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var canceled = false;
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
            body: SingleChildScrollView(
                child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: AgentRelationshipsSection(
                      agent: MockAgentRepository.agents
                          .firstWhere((a) => a.id == 'nova'),
                      agents: MockAgentRepository.agents,
                      relationships: [
                        MockRelationshipRepository.seedRelationships().first
                      ],
                      energy: .72,
                      currentInteraction: const PairInteraction(
                          id: 'pair',
                          firstId: 'nova',
                          secondId: 'luna',
                          kind: SocialInteractionKind.hug,
                          space: SocialSpaceLease('pair', 'cafe'),
                          phase: PairPhase.active),
                      events: [
                        SocialEncounterEvent(
                            DateTime(2026, 1, 5, 10),
                            'luna',
                            SocialInteractionKind.coffeeTogether,
                            true,
                            'Café compartido (simulado).')
                      ],
                      onCancel: () => canceled = true,
                    ))))));
    expect(find.text('Relaciones'), findsOneWidget);
    expect(find.text('Interés mutuo'), findsOneWidget);
    expect(find.text('Vínculo romántico'), findsNothing);
    expect(find.text('Abrazo con LUNA'), findsOneWidget);
    expect(find.textContaining('NOVA 72% / LUNA 71%'), findsOneWidget);
    expect(find.textContaining('Café compartido (simulado).'), findsOneWidget);
    await tester.tap(find.text('Rasgos de personalidad'));
    await tester.pumpAndSettle();
    expect(find.text('Sociabilidad: 86%'), findsOneWidget);
    expect(find.text('Romanticismo: 84%'), findsOneWidget);
    await tester.ensureVisible(find.text('Cancelar encuentro'));
    await tester.tap(find.text('Cancelar encuentro'));
    expect(canceled, isTrue);
    expect(tester.takeException(), isNull);
  });
}
