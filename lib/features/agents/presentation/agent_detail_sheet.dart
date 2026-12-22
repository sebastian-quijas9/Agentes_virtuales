import 'package:flutter/material.dart';

import '../domain/agent_profile.dart';
import 'agent_colors.dart';

class AgentDetailSheet extends StatelessWidget {
  const AgentDetailSheet(
      {super.key,
      required this.agent,
      this.isDancing = false,
      this.isWalking = false,
      this.destinationName,
      this.location,
      this.onToggleClub});

  final AgentProfile agent;
  final bool isDancing;
  final bool isWalking;
  final String? destinationName;
  final String? location;
  final VoidCallback? onToggleClub;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  height: 4,
                  width: 40,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(100),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    width: 56,
                    height: 64,
                    decoration: BoxDecoration(
                      color: const Color(0xFF304E50),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Image.asset(
                      'assets/images/agent_${agent.id}.png',
                      filterQuality: FilterQuality.high,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(agent.name,
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(
                                    color: AgentColors.name,
                                    fontWeight: FontWeight.w700)),
                        Text(agent.role,
                            style: const TextStyle(
                                color: AgentColors.role,
                                fontWeight: FontWeight.w500)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(spacing: 8, runSpacing: 8, children: [
                Chip(
                    label: Text(isWalking
                        ? 'CAMINANDO'
                        : isDancing
                            ? 'DESCANSO'
                            : agent.workState)),
                Chip(
                    label: Text(isWalking
                        ? 'EN CAMINO'
                        : isDancing
                            ? 'BAILANDO'
                            : agent.socialState == 'BAILANDO'
                                ? 'DESCANSANDO'
                                : agent.socialState)),
              ]),
              if (onToggleClub != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: FilledButton.icon(
                    onPressed: isWalking ? null : onToggleClub,
                    icon: Icon(isWalking
                        ? Icons.directions_walk
                        : isDancing
                            ? Icons.meeting_room_outlined
                            : Icons.nightlife_rounded),
                    label: Text(isWalking
                        ? 'En camino a ${destinationName ?? 'su destino'}'
                        : isDancing
                            ? 'Salir del club'
                            : 'Enviar al club'),
                  ),
                ),
              const SizedBox(height: 10),
              if (location != null) _section('UBICACIÓN', location!),
              _section('DEPARTAMENTO', agent.department),
              _section('TAREA ACTUAL (MOCK)', agent.currentTask),
              _section('PERSONALIDAD', agent.personality),
              const Text('HISTORIAL SIMULADO',
                  style: TextStyle(
                      color: Color(0xFF86D8CD), fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ...agent.recentActivity.map((item) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(children: [
                      const Icon(Icons.check_circle_outline,
                          size: 16, color: Color(0xFF82D3C3)),
                      const SizedBox(width: 8),
                      Expanded(child: Text(item)),
                    ]),
                  )),
              const SizedBox(height: 8),
              const Text(
                  'Esta información es simulada. Todavía no hay backend conectado.',
                  style: TextStyle(fontSize: 12, color: Colors.white54)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(String title, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF86D8CD),
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(value),
        ]),
      );
}
