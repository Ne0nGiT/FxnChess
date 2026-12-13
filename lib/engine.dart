import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'chess.dart';
import 'pgn.dart';

const maxElo = 3200;
const botLevels = [400, 600, 800, 1000, 1200, 1500, 1800, 2100, 2400, 2700, 3000, maxElo];
/// Lowest UCI_Elo Stockfish accepts; weaker levels are emulated.
const _floor = 1320;

String uci(Move m) => '${sq(m.from)}${sq(m.to)}${m.promo}';

class Engine {
  String? path;
  Process? _process;
  late Stream<String> _lines;
  Future<void> _busy = Future.value();
  final _random = Random();

  String _find() {
    if (path != null) return path!;
    if (Platform.isAndroid) {
      // Binaries can only run from the native library folder; libflutter.so lives there.
      final maps = File('/proc/self/maps').readAsStringSync();
      final dir = RegExp(r'\s(/\S+)/libflutter\.so').firstMatch(maps)![1];
      return '$dir/libstockfish.so';
    }
    final name = Platform.isWindows ? 'stockfish.exe' : 'stockfish';
    final local = '${File(Platform.resolvedExecutable).parent.path}${Platform.pathSeparator}$name';
    return File(local).existsSync() ? local : name;
  }

  void _send(String command) => _process!.stdin.writeln(command);

  Future<String> _ask(String command, String prefix, [void Function(String)? each]) {
    final reply = _lines.firstWhere((line) {
      each?.call(line);
      return line.startsWith(prefix);
    }).timeout(const Duration(seconds: 20));
    _send(command);
    return reply;
  }

  Future<void> _start() async {
    final p = await Process.start(_find(), []);
    p.stderr.drain<void>();
    _lines = p.stdout.transform(utf8.decoder).transform(const LineSplitter()).asBroadcastStream();
    _process = p;
    await _ask('uci', 'uciok');
    _send('setoption name Threads value 1');
    _send('setoption name Hash value 16');
  }

  /// One search at a time; position and legal moves are captured immediately.
  Future<Move> choose(Game game, int elo) {
    final legal = game.pos.legal();
    final position = 'position fen ${game.start}'
        '${game.moves.isEmpty ? '' : ' moves ${game.moves.map(uci).join(' ')}'}';
    final result = _busy.then((_) => _search(position, legal, elo));
    _busy = result.then<void>((_) {}, onError: (_) {});
    return result;
  }

  Future<Move> _search(String position, List<Move> legal, int elo) async {
    // Beginners blunder: below 1000, some moves are purely random.
    if (_random.nextDouble() < (1000 - elo) / 1000) return legal[_random.nextInt(legal.length)];
    try {
      if (_process == null) await _start();
      final weak = elo < _floor, limited = !weak && elo < maxElo;
      _send('setoption name UCI_LimitStrength value $limited');
      if (limited) _send('setoption name UCI_Elo value $elo');
      _send('setoption name MultiPV value ${weak ? 8 : 1}');
      _send(position);
      await _ask('isready', 'readyok');
      final scores = <String, int>{};
      final info = RegExp(r' score (cp|mate) (-?\d+).* pv (\S+)');
      final best = await _ask(weak ? 'go depth 5' : 'go movetime 700', 'bestmove', (line) {
        final m = info.firstMatch(line);
        if (m == null) return;
        final v = int.parse(m[2]!);
        scores[m[3]!] = m[1] == 'cp' ? v : (v > 0 ? 10000 : -10000);
      });
      var name = best.split(' ')[1];
      if (weak && scores.isNotEmpty) {
        final top = scores.values.reduce(max), heat = (_floor - elo) / 3 + 20;
        final weights = scores.map((k, v) => MapEntry(k, exp((v - top) / heat)));
        var roll = _random.nextDouble() * weights.values.reduce((a, b) => a + b);
        name = weights.keys.firstWhere((k) => (roll -= weights[k]!) <= 0, orElse: () => name);
      }
      return legal.firstWhere((m) => uci(m) == name);
    } catch (_) {
      dispose();
      rethrow;
    }
  }

  void dispose() {
    _process?.kill();
    _process = null;
  }
}
