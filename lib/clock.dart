/// (label, minutes, increment seconds)
const timeControls = [
  ('Không tính giờ', 0, 0),
  ('Bullet 1+0', 1, 0), ('Bullet 2+1', 2, 1),
  ('Blitz 3+2', 3, 2), ('Blitz 5+0', 5, 0),
  ('Rapid 10+0', 10, 0), ('Rapid 15+10', 15, 10),
  ('Classical 30+0', 30, 0), ('Classical 90+30', 90, 30),
];

/// Starts ticking after White's first move.
class ChessClock {
  ChessClock([this.base = Duration.zero, this.inc = Duration.zero]) : _left = [base, base];
  final Duration base, inc;
  List<Duration> _left;
  final _past = <List<Duration>>[];
  final _watch = Stopwatch();
  bool get timed => base > Duration.zero;
  bool get running => _watch.isRunning;

  Duration remaining(bool white, bool turn) {
    final d = _left[white ? 0 : 1] - (white == turn ? _watch.elapsed : Duration.zero);
    return d.isNegative ? Duration.zero : d;
  }

  void press(bool white) {
    if (!timed) return;
    _past.add([..._left]);
    _left[white ? 0 : 1] = remaining(white, white) + inc;
    _watch
      ..reset()
      ..start();
  }

  void undo() {
    if (_past.isEmpty) return;
    _left = _past.removeLast();
    _watch.reset();
    if (_past.isEmpty) _watch.stop();
  }

  void restore(int whiteMs, int blackMs) {
    _left = [Duration(milliseconds: whiteMs), Duration(milliseconds: blackMs)];
    if (timed) _watch.start();
  }

  void stop() => _watch.stop();
}

String clockText(Duration d) => d.inSeconds < 20
    ? (d.inMilliseconds / 1000).toStringAsFixed(1)
    : '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
