/// Reservas de recursos físicos. No contienen posiciones ni estados laborales.
class InteractionReservations {
  final Map<String, String> _owners = {};
  String? ownerOf(String pointId) => _owners[pointId];
  Map<String, String> get owners => Map.unmodifiable(_owners);

  bool reserve(String pointId, String agentId) {
    final owner = _owners[pointId];
    if (owner != null && owner != agentId) return false;
    _owners[pointId] = agentId;
    return true;
  }

  bool release(String pointId, String agentId) {
    if (_owners[pointId] != agentId) return false;
    _owners.remove(pointId);
    return true;
  }

  void releaseAgent(String agentId, {Set<String> except = const {}}) =>
      _owners.removeWhere(
          (point, owner) => owner == agentId && !except.contains(point));
  void clear() => _owners.clear();
}
