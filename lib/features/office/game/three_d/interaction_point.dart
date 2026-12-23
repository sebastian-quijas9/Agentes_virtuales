import '../../../simulation/domain/agent_routine.dart';
import 'geometry.dart';

class OfficeInteractionPoint {
  const OfficeInteractionPoint(
      {required this.id,
      required this.roomId,
      required this.label,
      required this.position,
      required this.approaches,
      required this.heading,
      required this.activities,
      this.furnitureId,
      this.seatHeight = 0});
  final String id, roomId, label;
  final String? furnitureId;
  final V3 position;
  final List<V3> approaches;
  final double heading, seatHeight;
  final Set<RoutineActivity> activities;
  bool get isSeat => seatHeight > 0;
}
