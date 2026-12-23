import 'package:flutter_test/flutter_test.dart';
import 'package:nexus_lab/features/agents/domain/agent_states.dart';
import 'package:nexus_lab/features/tasks/application/task_simulation_controller.dart';
import 'package:nexus_lab/features/tasks/data/mock_agent_task_repository.dart';
import 'package:nexus_lab/features/tasks/domain/agent_task.dart';

final _now = DateTime(2026, 1, 5, 9, 55);

AgentTask _task(String id, {TaskOrigin origin = TaskOrigin.mock}) =>
    AgentTask.create(
        id: id,
        assignedAgentId: 'atlas',
        project: 'DEMO',
        title: 'Tarea de prueba',
        description: 'No ejecuta trabajo real.',
        activity: WorkState.researching,
        origin: origin,
        createdAt: _now,
        steps: const [
          AgentTaskStep(id: 'one', title: 'Primer paso'),
          AgentTaskStep(id: 'two', title: 'Segundo paso')
        ]);

void main() {
  test('Las tareas Mock asignan el trabajo solicitado a los agentes existentes',
      () async {
    final tasks = await const MockAgentTaskRepository().getTasks();
    final assigned = {for (final task in tasks) task.assignedAgentId: task};
    expect(assigned['atlas']?.project, 'NEXUS MEDIA');
    expect(assigned['atlas']?.activity, WorkState.researching);
    expect(assigned['nova']?.activity, WorkState.writing);
    expect(assigned['byte']?.project, 'NEXUS TOOLS');
    expect(assigned['byte']?.activity, WorkState.coding);
    expect(assigned['echo']?.activity, WorkState.testing);
    expect(tasks.every((t) => t.isSimulated && t.events.isNotEmpty), isTrue);
    expect(tasks.map((t) => t.id).toSet().length, tasks.length);
  });

  test(
      'Una tarea mantiene snapshots inmutables y pasos ordenados hasta terminar',
      () {
    final queued = _task('immutable');
    expect(queued.workState, WorkState.idle);
    final running = queued.start(_now);
    expect(queued.status, TaskStatus.queued);
    expect(running.workState, WorkState.researching);
    expect(running.currentStep?.id, 'one');
    final next = running.completeStep(_now.add(const Duration(minutes: 1)));
    expect(next.progress, .5);
    expect(next.currentStep?.id, 'two');
    expect(running.progress, 0);
    final done = next.completeStep(_now.add(const Duration(minutes: 2)));
    expect(done.workState, WorkState.done);
    expect(done.progress, 1);
    expect(done.currentStep, isNull);
    expect(done.events.last.message,
        contains('No se ha producido un resultado real'));
    expect(() => done.completeStep(_now), throwsStateError);
    expect(() => done.resume(_now), throwsStateError);
    expect(() => running.start(_now), throwsStateError);
    expect(() => queued.steps.clear(), throwsUnsupportedError);
    expect(() => queued.events.clear(), throwsUnsupportedError);
  });

  test('Bloqueo, error y reanudación conservan el paso y el historial', () {
    final running = _task('interrupt').start(_now).completeStep(_now);
    final blocked = running.block(_now, 'Dependencia de ejemplo pendiente.');
    expect(blocked.workState, WorkState.blocked);
    expect(blocked.progress, .5);
    expect(() => blocked.completeStep(_now), throwsStateError);
    final failed = blocked.resume(_now).fail(_now, 'Error simulado.');
    expect(failed.workState, WorkState.error);
    final resumed = failed.resume(_now);
    expect(resumed.currentStep?.id, 'two');
    expect(resumed.workState, WorkState.researching);
    expect(resumed.events.map((e) => e.message), contains('Error simulado.'));
    expect(
        () => resumed.block(_now.subtract(const Duration(minutes: 1)), 'Antes'),
        throwsArgumentError);
  });

  test('El historial está acotado y conserva una secuencia estable', () {
    var task = _task('events').start(_now);
    for (var i = 0; i < 30; i++) {
      task = task.block(_now, 'Pausa simulada.').resume(_now);
    }
    expect(task.events.length, 32);
    expect(task.events.first.sequence, greaterThan(0));
    for (var i = 1; i < task.events.length; i++) {
      expect(task.events[i].sequence, task.events[i - 1].sequence + 1);
    }
  });

  test(
      'El controlador no pierde progreso al bloquear y no consume la tarea siguiente dos veces',
      () {
    final controller = TaskSimulationController(secondsPerStep: 10)
      ..load([_task('first'), _task('next')]);
    controller.update(9, _now);
    controller.block('first', _now, 'Pausa de ejemplo.');
    controller.update(100, _now);
    expect(controller.taskForAgent('atlas')?.progress, 0);
    controller.resume('first', _now);
    controller.update(1, _now);
    expect(controller.taskForAgent('atlas')?.progress, .5);
    controller.update(10, _now);
    expect(controller.tasks.first.status, TaskStatus.done);
    expect(controller.taskForAgent('atlas')?.id, 'next');
    expect(controller.taskForAgent('atlas')?.status, TaskStatus.queued);
    controller.update(1, _now);
    expect(controller.taskForAgent('atlas')?.status, TaskStatus.running);
    expect(controller.taskForAgent('atlas')?.progress, 0);
    expect(() => controller.load([_task('same'), _task('same')]),
        throwsArgumentError);
  });

  test('La simulación nunca avanza snapshots de tareas remotas', () {
    final remote = _task('remote', origin: TaskOrigin.remote).start(_now);
    final controller = TaskSimulationController()..load([remote]);
    controller.update(10000, _now.add(const Duration(days: 1)));
    expect(identical(controller.taskForAgent('atlas'), remote), isTrue);
    expect(() => controller.block(remote.id, _now, 'No permitido'),
        throwsStateError);
  });
}
