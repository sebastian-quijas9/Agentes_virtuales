import '../domain/agent_task.dart';
import '../../agents/domain/agent_states.dart';

/// Solo avanza tareas MOCK. Los snapshots remotos nunca se simulan.
class TaskSimulationController {
  TaskSimulationController({this.secondsPerStep = 24}) {
    if (!secondsPerStep.isFinite || secondsPerStep <= 0) {
      throw ArgumentError.value(secondsPerStep, 'secondsPerStep');
    }
  }
  final double secondsPerStep;
  final Map<String, AgentTask> _tasks = {};
  final Map<String, double> _elapsed = {};

  List<AgentTask> get tasks => List.unmodifiable(_tasks.values);
  AgentTask? taskForAgent(String id) {
    final assigned = _tasks.values.where((t) => t.assignedAgentId == id);
    return assigned.where((t) => t.status != TaskStatus.done).firstOrNull ??
        assigned.lastOrNull;
  }

  WorkState workStateFor(String id) =>
      taskForAgent(id)?.workState ?? WorkState.idle;

  void load(Iterable<AgentTask> tasks) {
    final next = tasks.toList();
    if (next.map((t) => t.id).toSet().length != next.length) {
      throw ArgumentError('Las tareas necesitan IDs únicos.');
    }
    _tasks
      ..clear()
      ..addEntries(next.map((t) => MapEntry(t.id, t)));
    _elapsed.clear();
  }

  bool update(double dt, DateTime now) {
    if (!dt.isFinite || dt <= 0) return false;
    var changed = false;
    final activeIds = _tasks.values
        .map((t) => t.assignedAgentId)
        .toSet()
        .map((id) => taskForAgent(id)?.id)
        .toSet();
    for (final entry in _tasks.entries.toList()) {
      var task = entry.value;
      if (!activeIds.contains(task.id)) continue;
      if (!task.isSimulated ||
          task.status == TaskStatus.done ||
          task.status == TaskStatus.blocked ||
          task.status == TaskStatus.error) {
        continue;
      }
      if (task.status == TaskStatus.queued) {
        task = task.start(now);
        changed = true;
      }
      var elapsed = (_elapsed[task.id] ?? 0) + dt;
      while (elapsed >= secondsPerStep && task.status == TaskStatus.running) {
        elapsed -= secondsPerStep;
        task = task.completeStep(now);
        changed = true;
      }
      _elapsed[task.id] = elapsed;
      _tasks[task.id] = task;
    }
    return changed;
  }

  void block(String taskId, DateTime now, String reason) =>
      _tasks[taskId] = _mockTask(taskId).block(now, reason);
  void fail(String taskId, DateTime now, String reason) =>
      _tasks[taskId] = _mockTask(taskId).fail(now, reason);
  void resume(String taskId, DateTime now) =>
      _tasks[taskId] = _mockTask(taskId).resume(now);

  AgentTask _mockTask(String id) {
    final task = _tasks[id];
    if (task == null || !task.isSimulated) {
      throw StateError('Solo se controlan tareas Mock desde la demo.');
    }
    return task;
  }
}
