import 'package:flutter/material.dart';

import '../../agents/domain/agent_profile.dart';
import '../../agents/domain/agent_states.dart';
import '../../simulation/application/office_simulation_controller.dart';
import '../../simulation/domain/simulated_clock.dart';

/// Controles de demostración, recogidos dentro de Áreas para despejar el mundo.
class SimulationControls extends StatefulWidget {
  const SimulationControls(
      {super.key,
      required this.simulation,
      required this.agents,
      required this.onRunningChanged,
      required this.onFreeDayChanged,
      required this.onHourSelected,
      required this.onInspectAgent});
  final OfficeSimulationController simulation;
  final List<AgentProfile> agents;
  final ValueChanged<bool> onRunningChanged;
  final void Function(String, bool) onFreeDayChanged;
  final ValueChanged<int> onHourSelected;
  final ValueChanged<String> onInspectAgent;

  @override
  State<SimulationControls> createState() => _SimulationControlsState();
}

class _SimulationControlsState extends State<SimulationControls> {
  String? _selected;
  @override
  Widget build(BuildContext context) {
    final simulation = widget.simulation;
    final id = _selected ?? widget.agents.first.id;
    final status = simulation.routines.statusFor(id);
    return ExpansionTile(
      key: const PageStorageKey('simulation-controls'),
      tilePadding: EdgeInsets.zero,
      leading: const Icon(Icons.science_outlined, size: 20),
      title: const Text('Simulación · MOCK', style: TextStyle(fontSize: 14)),
      subtitle: Text(
          '${simulation.clock.label} · ${simulation.running ? 'Activa' : 'En pausa'}',
          style: const TextStyle(fontSize: 12)),
      children: [
        SwitchListTile(
          key: const ValueKey('simulation-running'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Rutinas y tareas Mock'),
          subtitle: const Text('1 segundo = 1 minuto del reloj simulado.'),
          value: simulation.running,
          onChanged: simulation.ready ? widget.onRunningChanged : null,
        ),
        const Text(
            'Al pausar, las rutas en curso terminan. El reloj, las tareas y las decisiones se detienen.',
            style: TextStyle(fontSize: 12, color: Color(0xFFB7CCC2))),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final slot in const [
            (9, 'Jornada'),
            (10, 'Café'),
            (13, 'Descanso'),
            (19, 'Noche')
          ])
            ActionChip(
                label: Text('${slot.$2} ${slot.$1}:00'),
                onPressed: () => widget.onHourSelected(slot.$1)),
        ]),
        const SizedBox(height: 14),
        InputDecorator(
          decoration: const InputDecoration(
              labelText: 'Agente de prueba',
              border: OutlineInputBorder(),
              isDense: true),
          child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
            key: const ValueKey('simulation-agent'),
            value: id,
            isExpanded: true,
            isDense: true,
            items: [
              for (final agent in widget.agents)
                DropdownMenuItem(value: agent.id, child: Text(agent.name))
            ],
            onChanged: (next) => setState(() => _selected = next),
          )),
        ),
        SwitchListTile(
          key: const ValueKey('simulation-free-day'),
          contentPadding: EdgeInsets.zero,
          title: const Text('Día libre · FREE_DAY'),
          subtitle: Text(status.shiftOverrideUntil == null
              ? 'Prueba de 4 horas simuladas. No cancela sus tareas.'
              : 'Turno temporal hasta ${SimulatedClock.format(status.shiftOverrideUntil!)}. Sus tareas siguen por separado.'),
          value: status.shiftState == ShiftState.freeDay,
          onChanged: (value) => widget.onFreeDayChanged(id, value),
        ),
        Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
                onPressed: () => widget.onInspectAgent(id),
                icon: const Icon(Icons.person_outline, size: 18),
                label: const Text('Ver ficha del agente'))),
        const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
                'Solo simulación local. No se ejecutan agentes de IA ni servicios backend.',
                style: TextStyle(fontSize: 11, color: Color(0xFFB7CCC2)))),
      ],
    );
  }
}
