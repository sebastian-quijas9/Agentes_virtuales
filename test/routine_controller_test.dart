import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_lab/features/agents/data/mock_agent_repository.dart';
import 'package:nexus_lab/features/agents/domain/agent_states.dart';
import 'package:nexus_lab/features/simulation/application/agent_routine_controller.dart';
import 'package:nexus_lab/features/simulation/application/office_simulation_controller.dart';
import 'package:nexus_lab/features/simulation/domain/agent_routine.dart';
import 'package:nexus_lab/features/simulation/domain/simulated_clock.dart';
import 'package:nexus_lab/features/tasks/data/mock_agent_task_repository.dart';

final _start = DateTime(2026, 1, 5, 9);
final _atlas = MockAgentRepository.agents.first;

class _World implements RoutineWorld {
  final moves = <(String, String)>[];
  final walking = <String>{};
  bool blocked = false, instant = true;
  @override
  bool isWalking(String id) => walking.contains(id);
  @override
  String roomName(String id) => id;
  @override
  bool moveToRoom(String id, String room,
      {required bool forWork, RoutineActivity? activity}) {
    moves.add((id, room));
    if (blocked) return false;
    if (!instant) walking.add(id);
    return true;
  }
}

AgentRoutineController _controller(_World world) => AgentRoutineController(
    agents: [_atlas], world: world, workStateFor: (_) => WorkState.researching);

void main() {
  test('El horario y el turno eligen departamentos, descansos y vida social',
      () {
    const policy = RoutinePolicy();
    RoutinePlan choose(int hour,
            {ShiftState shift = ShiftState.onDuty,
            WorkState work = WorkState.researching,
            int cycle = 0}) =>
        policy.choose(
            agent: _atlas,
            shift: shift,
            work: work,
            time: DateTime(2026, 1, 5, hour),
            cycle: cycle);
    expect(choose(9).roomId, 'research');
    expect(choose(9).activity, RoutineActivity.work);
    expect(choose(10).roomId, 'cafe');
    expect(choose(13).activity, RoutineActivity.resting);
    expect(choose(19).roomId, 'club');
    expect(
        choose(9, work: WorkState.blocked).activity, RoutineActivity.waiting);
    expect(choose(9, work: WorkState.error).activity, RoutineActivity.waiting);
    expect(
        choose(9, work: WorkState.done).activity, RoutineActivity.celebrating);
    for (final hour in [0, 9, 13, 19]) {
      for (var cycle = 0; cycle < 8; cycle++) {
        final plan = choose(hour, shift: ShiftState.freeDay, cycle: cycle);
        expect(plan.activity, isNot(RoutineActivity.work));
        expect(['cafe', 'lounge', 'club'], contains(plan.roomId));
        expect(plan.minimumSeconds, greaterThanOrEqualTo(30));
      }
    }
  });

  test('Una actividad mantiene su duración mínima al cambiar el horario', () {
    final world = _World();
    final controller = _controller(world);
    controller.update(0, _start);
    expect(controller.statusFor('atlas').plan.activity, RoutineActivity.work);
    controller.update(20, DateTime(2026, 1, 5, 10));
    expect(world.moves.length, 1);
    expect(controller.statusFor('atlas').plan.activity, RoutineActivity.work);
    controller.update(16, DateTime(2026, 1, 5, 10));
    expect(world.moves.length, 2);
    expect(controller.statusFor('atlas').plan.activity,
        isNot(RoutineActivity.work));
    expect(() => controller.statusFor('unknown'), throwsArgumentError);
  });

  test(
      'La estancia empieza al llegar y no cambia de destino durante la caminata',
      () {
    final world = _World()..instant = false;
    final controller = _controller(world);
    controller.setShift('atlas', ShiftState.freeDay, _start);
    controller.update(0, _start);
    expect(controller.statusFor('atlas').phase, RoutinePhase.travelling);
    controller.update(100, _start.add(const Duration(hours: 1)));
    expect(world.moves.length, 1);
    world.walking.clear();
    controller.arrived('atlas', _start.add(const Duration(hours: 1)));
    controller.update(29, _start.add(const Duration(hours: 1, minutes: 29)));
    expect(world.moves.length, 1);
    controller.update(2, _start.add(const Duration(hours: 1, minutes: 31)));
    expect(world.moves.length, 2);
  });

  test('Una ruta bloqueada espera antes de reintentar y no cambia el trabajo',
      () {
    final world = _World()..blocked = true;
    final controller = _controller(world);
    controller.update(0, _start);
    expect(controller.statusFor('atlas').phase, RoutinePhase.blocked);
    expect(controller.statusFor('atlas').visualState, VisualState.idle);
    controller.update(19, _start);
    expect(world.moves.length, 1);
    world.blocked = false;
    controller.update(2, _start);
    expect(world.moves.length, 2);
    expect(controller.statusFor('atlas').visualState, VisualState.working);
  });

  test('Las órdenes manuales tienen prioridad temporal sobre el horario', () {
    final world = _World();
    final controller = _controller(world);
    controller.manualActivity('atlas', RoutineActivity.dancing, 'club', _start);
    controller.reconsiderSchedule();
    controller.update(44, _start);
    expect(controller.statusFor('atlas').manual, isTrue);
    expect(world.moves, isEmpty);
    controller.update(2, _start);
    expect(controller.statusFor('atlas').plan.roomId, 'research');
    expect(controller.statusFor('atlas').manual, isFalse);
    expect(
        () => controller.setShift('atlas', ShiftState.freeDay, _start,
            duration: Duration.zero),
        throwsArgumentError);
  });

  test('FREE_DAY cambia la vida visual mientras la tarea Mock sigue avanzando',
      () {
    final simulation =
        OfficeSimulationController(agents: [_atlas], world: _World());
    simulation.loadTasks(MockAgentTaskRepository.seedTasks()
        .where((t) => t.assignedAgentId == 'atlas'));
    simulation.start();
    simulation.update(1);
    expect(simulation.tasks.workStateFor('atlas'), WorkState.researching);
    simulation.routines
        .setShift('atlas', ShiftState.freeDay, simulation.clock.now);
    simulation.update(24);
    final life = simulation.routines.statusFor('atlas');
    expect(life.shiftState, ShiftState.freeDay);
    expect(life.visualState, isNot(VisualState.working));
    expect(life.socialState, isNot(SocialState.idle));
    expect(simulation.tasks.taskForAgent('atlas')?.completedSteps, 1);
    expect(simulation.tasks.workStateFor('atlas'), WorkState.researching);
  });

  test('El día libre temporal caduca sin cancelar ni sustituir la tarea', () {
    final simulation = OfficeSimulationController(
        agents: [_atlas],
        world: _World(),
        clock: SimulatedClock(start: _start));
    simulation.loadTasks(MockAgentTaskRepository.seedTasks()
        .where((t) => t.assignedAgentId == 'atlas'));
    // Mantener el reloj después de la creación de los ejemplos.
    simulation.setHour(9, 55);
    simulation.start();
    simulation.update(1);
    final id = simulation.tasks.taskForAgent('atlas')!.id;
    simulation.routines.setShift(
        'atlas', ShiftState.freeDay, simulation.clock.now,
        duration: const Duration(minutes: 2));
    simulation.update(1);
    expect(
        simulation.routines.statusFor('atlas').shiftState, ShiftState.freeDay);
    simulation.update(2);
    expect(
        simulation.routines.statusFor('atlas').shiftState, ShiftState.onDuty);
    expect(simulation.routines.statusFor('atlas').plan.roomId, 'research');
    expect(simulation.tasks.taskForAgent('atlas')?.id, id);
    expect(simulation.tasks.workStateFor('atlas'), WorkState.researching);
  });

  test('Pausar y liberar la simulación congela reloj, tareas y decisiones', () {
    final world = _World();
    final simulation =
        OfficeSimulationController(agents: [_atlas], world: world);
    simulation.loadTasks(MockAgentTaskRepository.seedTasks()
        .where((t) => t.assignedAgentId == 'atlas'));
    simulation.start();
    simulation.update(1);
    simulation.pause();
    final now = simulation.clock.now,
        task = simulation.tasks.taskForAgent('atlas');
    final decisions = world.moves.length;
    simulation.update(500);
    expect(simulation.clock.now, now);
    expect(identical(simulation.tasks.taskForAgent('atlas'), task), isTrue);
    expect(world.moves.length, decisions);
    simulation.start();
    simulation.update(1);
    expect(simulation.clock.now.isAfter(now), isTrue);
    simulation.dispose();
    simulation.start();
    expect(simulation.running, isFalse);
  });

  test('Cambiar de horario avanza el reloj y los eventos nunca retroceden', () {
    final clock = SimulatedClock();
    clock.jumpTo(19);
    final evening = clock.now;
    clock.jumpTo(9);
    expect(clock.now.isAfter(evening), isTrue);
    expect(clock.now.day, evening.day + 1);
    expect(() => clock.jumpTo(24), throwsArgumentError);
    final before = clock.now;
    clock.advance(double.nan);
    clock.advance(-1);
    expect(clock.now, before);
  });
}
