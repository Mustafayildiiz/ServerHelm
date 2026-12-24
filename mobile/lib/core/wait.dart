/// A pause before the next try.
///
/// It keeps when it began and not how much is left, so that it stays right while the
/// app is in the background.
class Wait {
  const Wait(this.start, this.length);

  final DateTime start;
  final Duration length;

  /// Zero when it is over. A clock that was set back ends it too: the backend counts
  /// for itself.
  Duration left(DateTime now) {
    final passed = now.difference(start);
    return passed.isNegative || passed >= length
        ? Duration.zero
        : length - passed;
  }

  bool isOver(DateTime now) => left(now) == Duration.zero;
}
