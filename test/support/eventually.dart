/// Waits until [done] is true, checking every 10 ms for up to [timeout].
///
/// Use this, not a fixed `Future.delayed`, before asserting that background
/// work has happened: CI machines are several times slower than a laptop, so
/// any guessed delay fails there sooner or later. It returns as soon as the
/// condition holds, and it does not throw on timeout: the `expect` that
/// follows then reports the actual value.
///
/// A fixed delay is still right for asserting that something does *not*
/// happen.
Future<void> eventually(
  bool Function() done, {
  Duration timeout = const Duration(seconds: 10),
}) async {
  final clock = Stopwatch()..start();
  while (!done() && clock.elapsed < timeout) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
