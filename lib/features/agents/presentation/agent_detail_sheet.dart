import 'package:flutter/material.dart';

import '../domain/agent_profile.dart';
import '../domain/agent_states.dart';
import '../../simulation/domain/agent_routine.dart';
import '../../simulation/domain/simulated_clock.dart';
import '../../tasks/domain/agent_task.dart';
import 'agent_colors.dart';

class AgentDetailSheet extends StatelessWidget {
  const AgentDetailSheet(
      {super.key,
      required this.agent,
      required this.routine,
      required this.visualState,
      required this.socialState,
      this.inTransit = false,
      this.inClub = false,
      this.interactionLabel,
      this.workstationLabel,
      this.relationshipsSection,
      this.onClubActivity,
      this.task,
      this.destinationName,
      this.location,
      this.onToggleClub});

  final AgentProfile agent;
  final AgentRoutineStatus routine;
  final VisualState visualState;
  final SocialState socialState;
  final AgentTask? task;
  final bool inTransit, inClub;
  final String? interactionLabel;
  final String? workstationLabel;
  final Widget? relationshipsSection;
  final ValueChanged<RoutineActivity>? onClubActivity;
  bool get isWalking => inTransit || visualState == VisualState.walking;
  bool get isDancing => visualState == VisualState.dancing;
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
              const Text('DEMOSTRACIÓN · DATOS MOCK',
                  style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 1,
                      color: AgentColors.activity)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                Chip(
                    label: Text(
                        'Trabajo: ${(task?.workState ?? WorkState.idle).label}')),
                Chip(label: Text('Social: ${socialState.label}')),
                Chip(label: Text('Turno: ${routine.shiftState.label}')),
                Chip(label: Text('Visual: ${visualState.label}')),
              ]),
              if (routine.shiftOverrideUntil != null)
                Text(
                    'Turno temporal hasta las ${SimulatedClock.format(routine.shiftOverrideUntil!)} del reloj simulado.',
                    style: const TextStyle(
                        fontSize: 12, color: AgentColors.activity)),
              if (routine.phase == RoutinePhase.blocked)
                const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                        'Ruta bloqueada: espera un paso libre y volverá a intentarlo.',
                        style: TextStyle(color: AgentColors.role))),
              if (onToggleClub != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: FilledButton.icon(
                    onPressed: isWalking ? null : onToggleClub,
                    icon: Icon(isWalking
                        ? Icons.directions_walk
                        : inClub
                            ? Icons.meeting_room_outlined
                            : Icons.nightlife_rounded),
                    label: Text(isWalking
                        ? 'En camino a ${destinationName ?? 'su destino'}'
                        : inClub
                            ? 'Salir del club'
                            : 'Enviar al club'),
                  ),
                ),
              const SizedBox(height: 10),
              if (inClub && onClubActivity != null)
                Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Wrap(spacing: 8, runSpacing: 6, children: [
                      for (final option in const [
                        (
                          RoutineActivity.dancing,
                          'Bailar',
                          Icons.music_note_rounded
                        ),
                        (
                          RoutineActivity.chatting,
                          'Conversar',
                          Icons.forum_outlined
                        ),
                        (
                          RoutineActivity.resting,
                          'Descansar',
                          Icons.weekend_outlined
                        )
                      ])
                        ActionChip(
                            avatar: Icon(option.$3, size: 16),
                            label: Text(option.$2),
                            onPressed: isWalking
                                ? null
                                : () => onClubActivity!(option.$1)),
                    ])),
              if (location != null) _section('UBICACIÓN', location!),
              if (interactionLabel != null)
                _section('INTERACCIÓN', interactionLabel!),
              _section('DEPARTAMENTO', agent.department),
              if (workstationLabel != null)
                _section('ESTACIÓN ASIGNADA', workstationLabel!),
              ..._taskDetails(),
              _section('PERSONALIDAD', agent.personality),
              if (relationshipsSection != null) relationshipsSection!,
              const Text('ÚLTIMOS EVENTOS DE TAREA (MOCK)',
                  style: TextStyle(
                      color: Color(0xFF86D8CD), fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (task == null) const Text('Sin eventos de tarea.'),
              for (final event
                  in task?.events.reversed.take(5) ?? <TaskEvent>[])
                _event(event.at, event.message),
              const SizedBox(height: 12),
              const Text('ÚLTIMOS EVENTOS DEL PERSONAJE',
                  style: TextStyle(
                      color: Color(0xFF86D8CD), fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              if (routine.events.isEmpty)
                const Text('Aún no ha cambiado de actividad.'),
              for (final event in routine.events.reversed.take(4))
                _event(event.at, event.message),
              const SizedBox(height: 8),
              const Text(
                  'Las tareas y sus avances son simulados. No se generan resultados reales ni hay un backend conectado.',
                  style: TextStyle(fontSize: 12, color: Colors.white54)),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _taskDetails() {
    final current = task;
    if (current == null) {
      return [_section('TAREA ACTUAL (MOCK)', 'Sin tarea asignada.')];
    }
    return [
      _section('PROYECTO (MOCK)', current.project),
      _section('TAREA ACTUAL (MOCK)', current.title),
      _section('DESCRIPCIÓN', current.description),
      Text(
          '${current.status.label} · ${current.completedSteps}/${current.steps.length} pasos de ejemplo',
          style: const TextStyle(color: AgentColors.activity)),
      const SizedBox(height: 8),
      LinearProgressIndicator(
          value: current.progress,
          color: AgentColors.activity,
          backgroundColor: const Color(0xFF324C57)),
      const SizedBox(height: 10),
      for (final step in current.steps)
        Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(
                  step.status == TaskStepStatus.done
                      ? Icons.check_circle_outline
                      : step.status == TaskStepStatus.active
                          ? Icons.play_circle_outline
                          : Icons.radio_button_unchecked,
                  size: 16,
                  color: step.status == TaskStepStatus.active
                      ? AgentColors.role
                      : AgentColors.activity),
              const SizedBox(width: 8),
              Expanded(child: Text(step.title)),
            ])),
      const SizedBox(height: 8),
    ];
  }

  Widget _event(DateTime at, String message) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(SimulatedClock.format(at),
            style: const TextStyle(color: AgentColors.activity, fontSize: 12)),
        const SizedBox(width: 9),
        Expanded(child: Text(message, style: const TextStyle(fontSize: 12))),
      ]));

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
