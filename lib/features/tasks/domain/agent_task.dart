import '../../agents/domain/agent_states.dart';

enum TaskStatus {
  queued,
  running,
  done,
  blocked,
  error;

  String get label => switch (this) {
        queued => 'En cola',
        running => 'En ejecución',
        done => 'Completada',
        blocked => 'Bloqueada',
        error => 'Error',
      };
}

enum TaskStepStatus { pending, active, done }

enum TaskOrigin { mock, remote }

class AgentTaskStep {
  const AgentTaskStep(
      {required this.id,
      required this.title,
      this.status = TaskStepStatus.pending});
  final String id, title;
  final TaskStepStatus status;

  AgentTaskStep withStatus(TaskStepStatus next) =>
      AgentTaskStep(id: id, title: title, status: next);
}

class TaskEvent {
  const TaskEvent(
      {required this.sequence, required this.at, required this.message});
  final int sequence;
  final DateTime at;
  final String message;
}

/// Snapshot inmutable. No conoce posiciones, turnos, Flame ni widgets.
class AgentTask {
  factory AgentTask.create({
    required String id,
    required String assignedAgentId,
    required String project,
    required String title,
    required String description,
    required WorkState activity,
    required List<AgentTaskStep> steps,
    required DateTime createdAt,
    TaskOrigin origin = TaskOrigin.mock,
  }) {
    if ([id, assignedAgentId, project, title, description]
            .any((s) => s.trim().isEmpty) ||
        !activity.isActive ||
        steps.isEmpty ||
        steps.map((s) => s.id).toSet().length != steps.length ||
        steps.any((s) =>
            s.id.isEmpty ||
            s.title.isEmpty ||
            s.status != TaskStepStatus.pending)) {
      throw ArgumentError(
          'La tarea necesita identidad, actividad y pasos pendientes únicos.');
    }
    return AgentTask._(id, assignedAgentId, project, title, description,
        activity, origin, TaskStatus.queued, steps, [
      TaskEvent(
          sequence: 0,
          at: createdAt,
          message: origin == TaskOrigin.mock
              ? 'Tarea de ejemplo creada (MOCK).'
              : 'Tarea creada.'),
    ]);
  }

  AgentTask._(
      this.id,
      this.assignedAgentId,
      this.project,
      this.title,
      this.description,
      this.activity,
      this.origin,
      this.status,
      Iterable<AgentTaskStep> steps,
      Iterable<TaskEvent> events)
      : steps = List.unmodifiable(steps),
        events = List.unmodifiable(events);

  final String id, assignedAgentId, project, title, description;
  final WorkState activity;
  final TaskOrigin origin;
  final TaskStatus status;
  final List<AgentTaskStep> steps;
  final List<TaskEvent> events;

  bool get isSimulated => origin == TaskOrigin.mock;
  WorkState get workState => switch (status) {
        TaskStatus.queued => WorkState.idle,
        TaskStatus.running => activity,
        TaskStatus.done => WorkState.done,
        TaskStatus.blocked => WorkState.blocked,
        TaskStatus.error => WorkState.error,
      };
  int get completedSteps =>
      steps.where((s) => s.status == TaskStepStatus.done).length;
  double get progress => completedSteps / steps.length;
  AgentTaskStep? get currentStep =>
      steps.where((s) => s.status == TaskStepStatus.active).firstOrNull;

  AgentTask start(DateTime at) {
    if (status != TaskStatus.queued) {
      throw StateError('Solo se inicia una tarea en cola.');
    }
    return _change(TaskStatus.running, at, 'Ejecución de ejemplo iniciada.',
        steps: [
          steps.first.withStatus(TaskStepStatus.active),
          ...steps.skip(1)
        ]);
  }

  AgentTask completeStep(DateTime at) {
    if (status != TaskStatus.running) {
      throw StateError('La tarea debe estar en ejecución.');
    }
    final index = steps.indexWhere((s) => s.status == TaskStepStatus.active);
    if (index < 0) throw StateError('No hay un paso activo.');
    final next = [...steps];
    next[index] = next[index].withStatus(TaskStepStatus.done);
    final finished = index == next.length - 1;
    if (!finished) {
      next[index + 1] = next[index + 1].withStatus(TaskStepStatus.active);
    }
    return _change(
        finished ? TaskStatus.done : TaskStatus.running,
        at,
        finished
            ? 'Flujo de ejemplo completado. No se ha producido un resultado real.'
            : 'Paso de ejemplo completado: ${steps[index].title}.',
        steps: next);
  }

  AgentTask block(DateTime at, String reason) =>
      _interrupt(TaskStatus.blocked, at, reason);
  AgentTask fail(DateTime at, String reason) =>
      _interrupt(TaskStatus.error, at, reason);

  AgentTask _interrupt(TaskStatus next, DateTime at, String reason) {
    if (status != TaskStatus.running && status != TaskStatus.queued) {
      throw StateError(
          'Solo se interrumpe una tarea pendiente o en ejecución.');
    }
    if (reason.trim().isEmpty) throw ArgumentError('Se necesita un motivo.');
    return _change(next, at, reason);
  }

  AgentTask resume(DateTime at) {
    if (status != TaskStatus.blocked && status != TaskStatus.error) {
      throw StateError('Solo se reanuda una tarea bloqueada o con error.');
    }
    final next = [...steps];
    if (!next.any((s) => s.status == TaskStepStatus.active)) {
      final first = next.indexWhere((s) => s.status == TaskStepStatus.pending);
      next[first] = next[first].withStatus(TaskStepStatus.active);
    }
    return _change(TaskStatus.running, at, 'Ejecución de ejemplo reanudada.',
        steps: next);
  }

  AgentTask _change(TaskStatus next, DateTime at, String message,
      {List<AgentTaskStep>? steps}) {
    if (at.isBefore(events.last.at)) {
      throw ArgumentError('Los eventos deben estar ordenados.');
    }
    final history = [
      ...events,
      TaskEvent(sequence: events.last.sequence + 1, at: at, message: message)
    ];
    return AgentTask._(
        id,
        assignedAgentId,
        project,
        title,
        description,
        activity,
        origin,
        next,
        steps ?? this.steps,
        history.skip(history.length > 32 ? history.length - 32 : 0));
  }
}

/// Sustituible por un repositorio de API sin introducir HTTP en la escena.
abstract interface class AgentTaskRepository {
  Future<List<AgentTask>> getTasks();
}
