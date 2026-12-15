/// Authoritative game server (pure Dart). Clients only send intentions.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'chess.dart';
import 'clock.dart';
import 'engine.dart' show uci;

const _grace = Duration(seconds: 30);

class _Player {
  _Player(this.id, this.elo, this.games);
  final String id;
  String name = '';
  int elo, games;
  WebSocket? socket;
  DateTime lost = DateTime.now();
  _Match? match;
  String vfx = 'v_launch';
  DateTime lastSound = DateTime(0);
  void send(Map<String, Object?> message) => socket?.add(jsonEncode(message));
}

class _Match {
  _Match(this.white, this.black, this.base, this.inc, this.rated)
      : clock = ChessClock(Duration(seconds: base), Duration(seconds: inc));
  final _Player white, black;
  final int base, inc;
  final bool rated;
  final ChessClock clock;
  final game = Game();
  final sounds = <String, Set<String>>{}; // distinct sounds used per player
  final started = DateTime.now();
  late Timer timer;

  Map<String, Object?> get state => {
        't': 'state',
        'moves': game.moves.map(uci).toList(),
        'left': [
          clock.remaining(true, game.pos.white).inMilliseconds,
          clock.remaining(false, game.pos.white).inMilliseconds,
        ],
      };

  Map<String, Object?> start(_Player p) {
    final other = p == white ? black : white;
    return {'t': 'start', 'white': p == white, 'name': other.name, 'elo': other.elo,
        'base': base, 'inc': inc, 'rated': rated};
  }
}

class GameServer {
  GameServer(this.secret, {this.soundGap = const Duration(milliseconds: 1500)});
  final String secret;
  final Duration soundGap;
  final _random = Random.secure();
  final _players = <String, _Player>{};
  final _queue = <(_Player, int, int, DateTime)>[];
  final _rooms = <String, (_Player, int, int)>{};
  HttpServer? _http;
  Timer? _matcher;

  Future<HttpServer> serve(int port) async {
    final http = _http = await HttpServer.bind(InternetAddress.anyIPv4, port);
    http.listen((request) async {
      if (WebSocketTransformer.isUpgradeRequest(request)) {
        _accept(await WebSocketTransformer.upgrade(request));
      } else {
        request.response.write('FxnChess OK');
        await request.response.close();
      }
    });
    _matcher = Timer.periodic(const Duration(seconds: 2), (_) => _matchmake());
    return http;
  }

  Future<void> close() async {
    _matcher?.cancel();
    for (final p in _players.values) {
      p.match?.timer.cancel();
    }
    await _http?.close(force: true);
  }

  String _sign(String body) => Hmac(sha256, utf8.encode(secret)).convert(utf8.encode(body)).toString();

  /// The signed token keeps ratings across restarts without a database.
  String _token(_Player p) {
    final body = base64Url.encode(utf8.encode(jsonEncode([p.id, p.elo, p.games])));
    return '$body.${_sign(body)}';
  }

  _Player _login(WebSocket socket, Map<String, dynamic> m) {
    var id = List.generate(16, (_) => _random.nextInt(16).toRadixString(16)).join();
    var elo = 1200, games = 0;
    final parts = '${m['token'] ?? ''}'.split('.');
    if (parts.length == 2 && _sign(parts[0]) == parts[1]) {
      final data = jsonDecode(utf8.decode(base64Url.decode(parts[0]))) as List;
      id = data[0] as String;
      elo = data[1] as int;
      games = data[2] as int;
    }
    // A rating already in memory beats an older token.
    final p = _players.putIfAbsent(id, () => _Player(id, elo, games));
    final name = '${m['name'] ?? 'Khách'}';
    p.name = name.substring(0, min(20, name.length));
    p.vfx = _id(m['vfx']) ?? 'v_launch';
    final old = p.socket;
    p.socket = socket;
    old?.close();
    final match = p.match;
    p.send({'t': 'welcome', 'elo': p.elo, 'token': _token(p), 'playing': match != null});
    if (match != null) {
      p.send(match.start(p));
      p.send(match.state);
    }
    return p;
  }

  void _accept(WebSocket socket) {
    socket.pingInterval = const Duration(seconds: 10);
    _Player? me;
    socket.listen((data) {
      try {
        final m = jsonDecode(data as String) as Map<String, dynamic>;
        if (m['t'] == 'hello') {
          me = _login(socket, m);
        } else if (me != null && me!.socket == socket) {
          _handle(me!, m);
        }
      } catch (_) {
        // Malformed input from a client is ignored.
      }
    }, onDone: () {
      final p = me;
      if (p == null || p.socket != socket) return;
      p.socket = null;
      p.lost = DateTime.now();
      _cancel(p);
    }, onError: (_) {});
  }

  void _cancel(_Player p) {
    _queue.removeWhere((q) => q.$1 == p);
    _rooms.removeWhere((_, r) => r.$1 == p);
  }

  void _handle(_Player p, Map<String, dynamic> m) {
    final match = p.match;
    if (match != null) {
      if (m['t'] == 'resign') {
        _end(match, match.game.moves.isEmpty
            ? 'Hủy ván'
            : p == match.white ? 'Đen thắng: Trắng đầu hàng' : 'Trắng thắng: Đen đầu hàng');
      } else if (m['t'] == 'move') {
        _move(match, p, '${m['m']}');
      } else if (m['t'] == 'sound') {
        _sound(match, p, _id(m['id']));
      }
      return;
    }
    _cancel(p);
    switch (m['t']) {
      case 'queue' || 'create':
        final base = (m['base'] as int).clamp(30, 10800), inc = (m['inc'] as int).clamp(0, 60);
        if (m['t'] == 'queue') {
          _queue.add((p, base, inc, DateTime.now()));
          p.send({'t': 'wait'});
          _matchmake();
        } else {
          const letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
          final code = List.generate(5, (_) => letters[_random.nextInt(letters.length)]).join();
          _rooms[code] = (p, base, inc);
          p.send({'t': 'wait', 'code': code});
        }
      case 'join':
        final room = _rooms.remove('${m['code']}'.trim().toUpperCase());
        if (room == null) {
          p.send({'t': 'error', 'message': 'Không có phòng này'});
        } else {
          _start(room.$1, p, room.$2, room.$3, false); // private rooms are unrated
        }
    }
  }

  String? _id(Object? value) =>
      value is String && RegExp(r'^[a-z0-9_]{1,30}$').hasMatch(value) ? value : null;

  /// At most 5 distinct sounds per player per match, rate limited, relayed to the opponent.
  void _sound(_Match match, _Player p, String? id) {
    final now = DateTime.now();
    if (id == null || now.difference(p.lastSound) < soundGap) return;
    final used = match.sounds.putIfAbsent(p.id, () => {});
    if (!used.contains(id) && used.length >= 5) {
      return p.send({'t': 'error', 'message': 'Chỉ được dùng 5 âm thanh mỗi trận'});
    }
    used.add(id);
    p.lastSound = now;
    (p == match.white ? match.black : match.white).send({'t': 'sound', 'id': id});
  }

  /// Same time control; the accepted rating gap grows while waiting.
  void _matchmake() {
    for (var i = 0; i < _queue.length; i++) {
      final (a, base, inc, since) = _queue[i];
      final gap = 200 + 50 * DateTime.now().difference(since).inSeconds;
      final j = _queue.indexWhere((q) =>
          q.$1 != a && q.$2 == base && q.$3 == inc && (q.$1.elo - a.elo).abs() <= gap);
      if (j < 0) continue;
      final b = _queue[j].$1;
      _cancel(a);
      _cancel(b);
      _start(a, b, base, inc, true);
      i = -1;
    }
  }

  void _start(_Player a, _Player b, int base, int inc, bool rated) {
    final swap = _random.nextBool();
    final match = _Match(swap ? b : a, swap ? a : b, base, inc, rated);
    a.match = b.match = match;
    a.send(match.start(a));
    b.send(match.start(b));
    match.timer = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick(match));
  }

  bool _flagged(_Match match) {
    final w = match.game.pos.white;
    if (!match.clock.running || match.clock.remaining(w, w) > Duration.zero) return false;
    _end(match, match.game.pos.cannotWin(!w)
        ? 'Hòa: hết giờ, đối thủ không đủ quân'
        : '${w ? 'Đen' : 'Trắng'} thắng: đối thủ hết giờ');
    return true;
  }

  void _tick(_Match match) {
    if (_flagged(match)) return;
    final now = DateTime.now();
    if (match.game.moves.isEmpty && now.difference(match.started) > _grace) {
      return _end(match, 'Hủy ván: không đi nước đầu');
    }
    for (final p in [match.white, match.black]) {
      if (p.socket == null && now.difference(p.lost) > _grace) {
        return _end(match, '${p == match.white ? 'Đen' : 'Trắng'} thắng: đối thủ thoát');
      }
    }
  }

  void _move(_Match match, _Player p, String move) {
    final game = match.game, white = game.pos.white;
    if (p != (white ? match.white : match.black) || _flagged(match)) return;
    final legal = game.pos.legal().where((x) => uci(x) == move);
    if (legal.isEmpty) return p.send(match.state);
    match.clock.press(white);
    game.play(legal.first);
    match.white.send(match.state);
    match.black.send(match.state);
    final result = game.result;
    if (result != null) _end(match, result);
  }

  void _end(_Match match, String result) {
    final white = match.white, black = match.black;
    if (white.match != match) return;
    match.timer.cancel();
    match.clock.stop();
    white.match = black.match = null;
    var change = 0, other = 0;
    if (match.rated && !result.startsWith('Hủy')) {
      final score = result.startsWith('Hòa') ? .5 : (result.startsWith('Trắng') ? 1.0 : 0.0);
      int delta(_Player a, _Player b, double s) {
        final k = a.games < 30 ? 40 : (a.elo < 2400 ? 20 : 10);
        return (k * (s - 1 / (1 + pow(10, (b.elo - a.elo) / 400)))).round();
      }

      change = delta(white, black, score);
      other = delta(black, white, 1 - score);
      white
        ..elo += change
        ..games += 1;
      black
        ..elo += other
        ..games += 1;
    }
    final winner = result.startsWith('Trắng') ? white : (result.startsWith('Đen') ? black : null);
    for (final (p, d) in [(white, change), (black, other)]) {
      p.send({
        't': 'over',
        'result': result,
        'elo': p.elo,
        'delta': d,
        'token': _token(p),
        'vfx': winner?.vfx, // both players watch the winner's checkmate animation
      });
    }
  }
}
