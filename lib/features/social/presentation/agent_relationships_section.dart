import 'package:flutter/material.dart';

import '../../agents/domain/agent_profile.dart';
import '../../simulation/domain/simulated_clock.dart';
import '../domain/agent_relationship.dart';
import '../domain/social_interaction.dart';

class AgentRelationshipsSection extends StatelessWidget {
  const AgentRelationshipsSection(
      {super.key,
      required this.agent,
      required this.agents,
      required this.relationships,
      required this.events,
      required this.energy,
      this.currentInteraction,
      this.onCancel});
  final AgentProfile agent;
  final List<AgentProfile> agents;
  final List<AgentRelationship> relationships;
  final List<SocialEncounterEvent> events;
  final double energy;
  final PairInteraction? currentInteraction;
  final VoidCallback? onCancel;
  String _name(String id) =>
      agents.where((a) => a.id == id).firstOrNull?.name ?? id;
  String _percent(double value) => '${value.round()}%';

  @override
  Widget build(BuildContext context) {
    final sorted = [...relationships]..sort((a, b) {
        final rankA = a.romanticBond
            ? 2
            : a.isFriend
                ? 1
                : 0;
        final rankB = b.romanticBond
            ? 2
            : b.isFriend
                ? 1
                : 0;
        return rankA == rankB
            ? b.affinity.compareTo(a.affinity)
            : rankB.compareTo(rankA);
      });
    final pair = currentInteraction;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Divider(height: 28),
      Text('Relaciones',
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(color: const Color(0xFFB5DBCB))),
      const SizedBox(height: 4),
      const Text('Vínculos ficticios · evolucionan con encuentros completados.',
          style: TextStyle(fontSize: 12, color: Color(0xFFB7CCC2))),
      const SizedBox(height: 8),
      Text('Energía social disponible: ${_percent(energy * 100)}',
          style: const TextStyle(fontSize: 12)),
      ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Rasgos de personalidad',
              style: TextStyle(fontSize: 13)),
          children: [
            Wrap(spacing: 8, runSpacing: 6, children: [
              for (final trait in [
                ('Sociabilidad', agent.traits.sociability),
                ('Reserva social', agent.traits.socialEnergy),
                ('Timidez', agent.traits.shyness),
                ('Creatividad', agent.traits.creativity),
                ('Humor', agent.traits.humor),
                ('Romanticismo', agent.traits.romanticism)
              ])
                Chip(
                    label: Text('${trait.$1}: ${_percent(trait.$2 * 100)}',
                        style: const TextStyle(fontSize: 11))),
            ]),
            const SizedBox(height: 10)
          ]),
      if (pair != null)
        Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: const Color(0xFF304653),
                borderRadius: BorderRadius.circular(12)),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  pair.phase == PairPhase.gathering
                      ? 'Encuentro con ${_name(pair.partnerOf(agent.id))} · en camino'
                      : '${pair.kind.label} con ${_name(pair.partnerOf(agent.id))}',
                  style: const TextStyle(color: Color(0xFFF0BDD4))),
              TextButton.icon(
                  onPressed: onCancel,
                  icon: const Icon(Icons.close, size: 16),
                  label: const Text('Cancelar encuentro')),
            ])),
      if (sorted.isEmpty)
        const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('Todavía no hay vínculos registrados.')),
      for (final relation in sorted)
        Container(
            width: double.infinity,
            padding: const EdgeInsets.all(11),
            margin: const EdgeInsets.only(bottom: 9),
            decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFF4B6167)),
                borderRadius: BorderRadius.circular(12)),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(
                    relation.romanticBond
                        ? Icons.favorite
                        : relation.isFriend
                            ? Icons.people_outline
                            : Icons.forum_outlined,
                    size: 17,
                    color: const Color(0xFFF0BDD4)),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(_name(relation.other(agent.id)),
                        style: const TextStyle(fontWeight: FontWeight.w600))),
                Text(
                    relation.romanticBond
                        ? 'Vínculo romántico'
                        : relation.hasMutualInterest
                            ? 'Interés mutuo'
                            : relation.isFriend
                                ? 'Amistad'
                                : 'Conocidos',
                    style: const TextStyle(
                        fontSize: 11, color: Color(0xFFF0BDD4))),
              ]),
              const SizedBox(height: 7),
              Text(
                  'Afinidad ${_percent(relation.affinity)} · Confianza ${_percent(relation.trust)} · Amistad ${_percent(relation.friendship)}',
                  style: const TextStyle(fontSize: 11)),
              const SizedBox(height: 4),
              Text(
                  'Interés romántico: ${agent.name} ${_percent(relation.interestFrom(agent.id))} / '
                  '${_name(relation.other(agent.id))} ${_percent(relation.interestFrom(relation.other(agent.id)))}',
                  style:
                      const TextStyle(fontSize: 11, color: Color(0xFFB7CCC2))),
              if (relation.events.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(relation.events.last.message,
                        style: const TextStyle(
                            fontSize: 11, color: Color(0xFFB7CCC2)))),
            ])),
      const SizedBox(height: 8),
      const Text('ACONTECIMIENTOS SOCIALES',
          style: TextStyle(
              fontSize: 11,
              color: Color(0xFFB5DBCB),
              fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      if (events.isEmpty)
        const Text('Aún no hay encuentros nuevos en esta sesión.',
            style: TextStyle(fontSize: 12)),
      for (final event in events.reversed.take(6))
        Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
                '${SimulatedClock.format(event.at)} · ${_name(event.partnerId)} · ${event.message}',
                style: const TextStyle(fontSize: 12))),
      const Divider(height: 28),
    ]);
  }
}
