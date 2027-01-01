class SingleFlightAction {
  bool _inFlight = false;

  bool get inFlight => _inFlight;

  Future<bool> run(Future<void> Function() action) async {
    if (_inFlight) return false;
    _inFlight = true;
    try {
      await action();
      return true;
    } finally {
      _inFlight = false;
    }
  }
}
