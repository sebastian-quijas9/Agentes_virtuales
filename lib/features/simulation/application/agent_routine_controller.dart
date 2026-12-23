import '../../agents/domain/agent_profile.dart';
import '../../agents/domain/agent_states.dart';
import '../domain/agent_routine.dart';

class _Routine {
  _Routine(this.profile, int index)
      : plan = RoutinePlan(
            profile.initialShift == ShiftState.freeDay
                ? RoutineActivity.dancing
                : RoutineActivity.waiting,
            profile.initialShift == ShiftState.freeDay
                ? 'club'
                : profile.homeRoomId),
        remaining = 20 + index * 3.0,
        cycle = index;
  final AgentProfile profile;
  RoutinePlan plan;
  RoutinePhase phase = RoutinePhase.active;
  ShiftState? override;
  DateTime? overrideUntil;
  double remaining;
  int cycle;
  bool forced = true, manual = false;
  bool needsReposition = false;
  final List<RoutineEvent> events = [];
  ShiftState get shift => override ?? profile.initialShift;
  void log(DateTime now, String message) {
    events.add(RoutineEvent(now, message));
    if (events.length > 24) events.removeAt(0);
  }

  AgentRoutineStatus get status => AgentRoutineStatus(
      shiftState: shift,
      plan: plan,
      phase: phase,
      shiftOverrideUntil: overrideUntil,
      manual: manual,
      events: events);
}

class AgentRoutineController {
  AgentRoutineController(
      {required Iterable<AgentProfile> agents,
      required this.world,
      required this.workStateFor,
      this.socialEnergyFor,
      this.policy = const RoutinePolicy()}) {
    var index = 0;
    for (final agent in agents) {
      _routines[agent.id] = _Routine(agent, index++);
    }
  }
  final RoutineWorld world;
  final WorkState Function(String) workStateFor;
  final double? Function(String)? socialEnergyFor;
  final Set<String> _socialHolds = {};
  bool isSociallyHeld(String id) => _socialHolds.contains(id);
  void holdForSocial(Iterable<String> ids) => _socialHolds.addAll(ids);
  void releaseFromSocial(Iterable<String> ids) {
    for (final id in ids) {
      _socialHolds.remove(id);
      final entry = _entry(id);
      entry.forced = true;
      entry.needsReposition = true;
    }
  }

  final RoutinePolicy policy;
  final Map<String, _Routine> _routines = {};

  AgentRoutineStatus statusFor(String id) => _entry(id).status;
  _Routine _entry(String id) =>
      _routines[id] ?? (throw ArgumentError.value(id, 'agentId'));

  bool update(double dt, DateTime now) {
    if (!dt.isFinite || dt < 0) return false;
    var changed = false;
    for (final entry in _routines.values) {
      if (entry.overrideUntil != null && !now.isBefore(entry.overrideUntil!)) {
        entry.override = null;
        entry.overrideUntil = null;
        entry.forced = true;
        entry.manual = false;
        entry.log(
            now, 'Terminó el turno temporal; vuelve a su jornada habitual.');
        changed = true;
      }
      if (world.isWalking(entry.profile.id)) continue;
      if (_socialHolds.contains(entry.profile.id)) continue;
      if (entry.phase == RoutinePhase.travelling) {
        arrived(entry.profile.id, now);
        changed = true;
      }
      entry.remaining -= dt;
      if (!entry.forced && entry.remaining > 0) continue;
      entry.forced = false;
      entry.manual = false;
      final plan = policy.choose(
          agent: entry.profile,
          shift: entry.shift,
          work: workStateFor(entry.profile.id),
          time: now,
          socialEnergy: socialEnergyFor?.call(entry.profile.id),
          cycle: entry.cycle);
      if (!entry.needsReposition &&
          entry.phase == RoutinePhase.active &&
          plan.activity == entry.plan.activity &&
          plan.roomId == entry.plan.roomId) {
        entry.remaining = plan.minimumSeconds;
        entry.cycle++;
        continue;
      }
      final moved = world.moveToRoom(entry.profile.id, plan.roomId,
          activity: plan.activity,
          forWork: plan.activity == RoutineActivity.work ||
              plan.activity == RoutineActivity.waiting);
      if (!moved) {
        if (entry.phase != RoutinePhase.blocked ||
            entry.plan.roomId != plan.roomId) {
          entry.log(now,
              'No hay paso libre hacia ${world.roomName(plan.roomId)}; espera y volverá a intentarlo.');
        }
        entry.plan = plan;
        entry.phase = RoutinePhase.blocked;
        entry.remaining = 20;
        changed = true;
        continue;
      }
      entry.plan = plan;
      entry.needsReposition = false;
      entry.phase = world.isWalking(entry.profile.id)
          ? RoutinePhase.travelling
          : RoutinePhase.active;
      entry.remaining = plan.minimumSeconds;
      entry.cycle++;
      entry.log(
          now,
          entry.phase == RoutinePhase.travelling
              ? 'Camina hacia ${world.roomName(plan.roomId)}: ${plan.activity.label.toLowerCase()}.'
              : 'Actividad: ${plan.activity.label.toLowerCase()}.');
      changed = true;
    }
    return changed;
  }

  void arrived(String id, DateTime now) {
    final entry = _entry(id);
    entry.phase = RoutinePhase.active;
    entry.remaining = entry.plan.minimumSeconds;
    entry.log(now,
        'Llegó a ${world.roomName(entry.plan.roomId)}: ${entry.plan.activity.label.toLowerCase()}.');
  }

  void manualActivity(
      String id, RoutineActivity activity, String roomId, DateTime now) {
    final entry = _entry(id);
    entry.plan = RoutinePlan(activity, roomId, minimumSeconds: 45);
    entry.phase =
        world.isWalking(id) ? RoutinePhase.travelling : RoutinePhase.active;
    entry.remaining = 45;
    entry.forced = false;
    entry.manual = true;
    entry.needsReposition = false;
    entry.log(now,
        'Indicación manual: ${activity.label.toLowerCase()} (45 s al llegar).');
  }

  void setShift(String id, ShiftState shift, DateTime now,
      {Duration duration = const Duration(hours: 4)}) {
    if (duration <= Duration.zero) {
      throw ArgumentError.value(duration, 'duration');
    }
    final entry = _entry(id);
    entry.override = shift;
    entry.overrideUntil = now.add(duration);
    entry.forced = true;
    entry.manual = false;
    if (shift == ShiftState.freeDay &&
        entry.plan.activity == RoutineActivity.work) {
      entry.plan = RoutinePlan(RoutineActivity.waiting, entry.plan.roomId);
    }
    entry.log(
        now, 'Turno temporal: ${shift.code}. Sus tareas siguen por separado.');
  }

  void reconsiderSchedule() {
    for (final entry in _routines.values) {
      if (!entry.manual) entry.forced = true;
    }
  }
}
