import '../../agents/domain/agent_profile.dart';
import '../../agents/domain/agent_states.dart';

enum RoutineActivity {
  work,
  waiting,
  coffee,
  chatting,
  resting,
  dancing,
  celebrating;

  SocialState get socialState => switch (this) {
        work || waiting => SocialState.idle,
        coffee => SocialState.coffee,
        chatting => SocialState.chatting,
        resting => SocialState.resting,
        dancing => SocialState.dancing,
        celebrating => SocialState.celebrating,
      };
  String get label => switch (this) {
        work => 'En su puesto de trabajo',
        waiting => 'Esperando una tarea',
        _ => socialState.label,
      };
}

enum RoutinePhase { travelling, active, blocked }

class RoutineEvent {
  const RoutineEvent(this.at, this.message);
  final DateTime at;
  final String message;
}

class RoutinePlan {
  const RoutinePlan(this.activity, this.roomId, {this.minimumSeconds = 30});
  final RoutineActivity activity;
  final String roomId;
  final double minimumSeconds;
}

/// Snapshot de la vida del personaje. Nunca contiene ni cambia WorkState.
class AgentRoutineStatus {
  AgentRoutineStatus(
      {required this.shiftState,
      required this.plan,
      required this.phase,
      this.shiftOverrideUntil,
      this.manual = false,
      Iterable<RoutineEvent> events = const []})
      : events = List.unmodifiable(events);
  final ShiftState shiftState;
  final RoutinePlan plan;
  final RoutinePhase phase;
  final DateTime? shiftOverrideUntil;
  final bool manual;
  final List<RoutineEvent> events;

  SocialState get socialState => phase == RoutinePhase.active
      ? plan.activity.socialState
      : SocialState.idle;
  VisualState get visualState => switch (phase) {
        RoutinePhase.travelling => VisualState.walking,
        RoutinePhase.blocked => VisualState.idle,
        RoutinePhase.active => switch (plan.activity) {
            RoutineActivity.work => shiftState == ShiftState.onDuty
                ? VisualState.working
                : VisualState.idle,
            RoutineActivity.dancing => VisualState.dancing,
            RoutineActivity.resting => VisualState.resting,
            RoutineActivity.coffee => VisualState.drinking,
            _ => VisualState.idle,
          },
      };
  String get label => phase == RoutinePhase.blocked
      ? 'Ruta bloqueada · esperando paso'
      : plan.activity.label;
}

/// Adaptador implementado por la oficina; el controlador no conoce Flame.
abstract interface class RoutineWorld {
  bool isWalking(String agentId);
  String roomName(String roomId);
  bool moveToRoom(String agentId, String roomId,
      {required bool forWork, RoutineActivity? activity});
}

class RoutinePolicy {
  const RoutinePolicy();
  bool isWorkTime(DateTime time) => time.hour >= 9 && time.hour < 18;

  RoutinePlan choose(
      {required AgentProfile agent,
      required ShiftState shift,
      required WorkState work,
      required DateTime time,
      required int cycle,
      double? socialEnergy}) {
    if (shift == ShiftState.freeDay || !isWorkTime(time)) {
      if ((socialEnergy ?? agent.traits.socialEnergy) < .2) {
        return _social(RoutineActivity.resting);
      }
      final activities = time.hour >= 18 || time.hour < 9
          ? [
              RoutineActivity.dancing,
              RoutineActivity.resting,
              RoutineActivity.chatting,
              RoutineActivity.coffee
            ]
          : time.hour >= 12
              ? [
                  RoutineActivity.resting,
                  RoutineActivity.coffee,
                  RoutineActivity.chatting,
                  RoutineActivity.dancing
                ]
              : [
                  RoutineActivity.coffee,
                  RoutineActivity.chatting,
                  RoutineActivity.resting,
                  RoutineActivity.dancing
                ];
      final bias = agent.traits.socialEnergy > .8
          ? 2
          : agent.traits.shyness > .7
              ? 1
              : 0;
      final activity = activities[(cycle + bias) % activities.length];
      final base = _social(activity,
          inClub: (time.hour >= 18 || time.hour < 9) &&
              activity == RoutineActivity.chatting);
      return RoutinePlan(base.activity, base.roomId,
          minimumSeconds:
              base.minimumSeconds + (agent.traits.sociability > .8 ? 15 : 0));
    }
    if (time.hour == 13) {
      return _social(
          cycle.isEven ? RoutineActivity.resting : RoutineActivity.chatting);
    }
    if (time.hour == 10 || (time.hour == 16 && time.minute < 30)) {
      return _social(
          cycle.isEven ? RoutineActivity.coffee : RoutineActivity.chatting);
    }
    if (work == WorkState.done) {
      return _social([
        RoutineActivity.celebrating,
        RoutineActivity.resting,
        RoutineActivity.chatting
      ][cycle % 3]);
    }
    return RoutinePlan(
        work.isActive ? RoutineActivity.work : RoutineActivity.waiting,
        agent.homeRoomId,
        minimumSeconds: 35);
  }

  RoutinePlan _social(RoutineActivity activity, {bool inClub = false}) =>
      RoutinePlan(
          activity,
          switch (activity) {
            RoutineActivity.coffee => 'cafe',
            RoutineActivity.dancing => 'club',
            _ => inClub ? 'club' : 'lounge',
          },
          minimumSeconds: activity == RoutineActivity.dancing ? 40 : 30);
}
