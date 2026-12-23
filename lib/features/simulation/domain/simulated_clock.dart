/// Un segundo de simulación equivale por defecto a un minuto del reloj.
class SimulatedClock {
  SimulatedClock({DateTime? start, this.minutesPerSecond = 1})
      : _now = start ?? DateTime(2026, 1, 5, 9, 55) {
    if (!minutesPerSecond.isFinite || minutesPerSecond <= 0) {
      throw ArgumentError.value(minutesPerSecond, 'minutesPerSecond');
    }
  }
  DateTime _now;
  final double minutesPerSecond;
  DateTime get now => _now;
  String get label => format(now);
  static String format(DateTime time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  void advance(double seconds) {
    if (!seconds.isFinite || seconds <= 0) return;
    _now = _now.add(Duration(
        microseconds:
            (seconds * minutesPerSecond * Duration.microsecondsPerMinute)
                .round()));
  }

  /// Nunca retrocede: evita desordenar los eventos al probar otro horario.
  void jumpTo(int hour, [int minute = 0]) {
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      throw ArgumentError('Hora simulada inválida.');
    }
    var next = DateTime(now.year, now.month, now.day, hour, minute);
    if (next.isBefore(now)) next = next.add(const Duration(days: 1));
    _now = next;
  }
}
