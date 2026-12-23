import '../../agents/domain/agent_profile.dart';
import '../../tasks/application/task_simulation_controller.dart';
import '../../tasks/domain/agent_task.dart';
import '../../social/application/social_simulation_controller.dart';
import '../../social/domain/social_interaction.dart';
import '../domain/agent_routine.dart';
import '../domain/simulated_clock.dart';
import 'agent_routine_controller.dart';

/// La escena llama update; no hay timers que sobrevivan a la pantalla.
class OfficeSimulationController {
  OfficeSimulationController(
      {required Iterable<AgentProfile> agents,
      required RoutineWorld world,
      SimulatedClock? clock,
      TaskSimulationController? tasks,
      SocialInteractionWorld? socialWorld,
      SocialRandom? socialRandom,
      SocialConfig socialConfig = const SocialConfig()})
      : clock = clock ?? SimulatedClock(),
        tasks = tasks ?? TaskSimulationController() {
    routines = AgentRoutineController(
        agents: agents,
        world: world,
        workStateFor: this.tasks.workStateFor,
        socialEnergyFor: (id) => social?.energyFor(id));
    social = socialWorld == null
        ? null
        : SocialSimulationController(
            agents: agents,
            world: socialWorld,
            routines: routines,
            random: socialRandom,
            config: socialConfig);
  }
  final SimulatedClock clock;
  final TaskSimulationController tasks;
  late final AgentRoutineController routines;
  late final SocialSimulationController? social;
  bool _running = false;
  bool get running => _running;
  bool ready = false;
  bool _released = false;
  void loadTasks(Iterable<AgentTask> value) {
    if (_released) return;
    tasks.load(value);
    ready = true;
  }

  void start() {
    if (!_released && ready) _running = true;
  }

  void pause() {
    _running = false;
    social?.coordinator.cancelAll(clock.now);
  }

  bool update(double dt) {
    if (!_running || _released || !dt.isFinite || dt <= 0) return false;
    final minute = clock.now;
    clock.advance(dt);
    final workChanged = tasks.update(dt, clock.now);
    final routinesChanged = routines.update(dt, clock.now);
    final socialChanged = social?.update(dt, clock.now) ?? false;
    return workChanged ||
        routinesChanged ||
        socialChanged ||
        minute.minute != clock.now.minute;
  }

  void setHour(int hour, [int minute = 0]) {
    social?.coordinator
        .cancelAll(clock.now, reason: 'Cambió el horario de la simulación.');
    clock.jumpTo(hour, minute);
    routines.reconsiderSchedule();
  }

  void dispose() {
    social?.dispose(clock.now);
    _running = false;
    _released = true;
  }
}
