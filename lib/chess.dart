/// Board index 0 = a8, 63 = h1. Uppercase = white, '' = empty.
const startFen = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1';
const _knight = [[1, 2], [2, 1], [-1, 2], [-2, 1], [1, -2], [2, -1], [-1, -2], [-2, -1]];
const _diag = [[1, 1], [1, -1], [-1, 1], [-1, -1]];
const _orth = [[1, 0], [-1, 0], [0, 1], [0, -1]];
bool isWhite(String p) => p == p.toUpperCase();

class Move {
  const Move(this.from, this.to, [this.promo = '']);
  final int from, to;
  final String promo;
}

/// Geometry only, used to accept premoves.
bool reaches(String p, int from, int to) {
  final dr = to ~/ 8 - from ~/ 8, dc = to % 8 - from % 8;
  final a = dr.abs(), b = dc.abs(), dir = isWhite(p) ? -1 : 1;
  if (from == to) return false;
  return switch (p.toLowerCase()) {
    'n' => a * b == 2,
    'b' => a == b,
    'r' => a == 0 || b == 0,
    'q' => a == b || a == 0 || b == 0,
    'k' => (a <= 1 && b <= 1) || (a == 0 && b == 2),
    _ => (b <= 1 && dr == dir) ||
        (b == 0 && dr == 2 * dir && from ~/ 8 == (isWhite(p) ? 6 : 1)),
  };
}

class Position {
  Position(this.board, this.white, this.castle, this.ep, this.half);
  final List<String> board;
  final bool white;
  final String castle;
  final int ep, half;

  factory Position.fen(String fen) {
    final f = fen.split(' ');
    final b = <String>[];
    for (final c in f[0].split('')) {
      if (c == '/') continue;
      final n = int.tryParse(c);
      n == null ? b.add(c) : b.addAll(List.filled(n, ''));
    }
    final ep = f[3] == '-' ? -1 : (8 - int.parse(f[3][1])) * 8 + f[3].codeUnitAt(0) - 97;
    return Position(b, f[1] == 'w', f[2], ep, int.parse(f[4]));
  }

  String? _at(int r, int c) => r < 0 || r > 7 || c < 0 || c > 7 ? null : board[r * 8 + c];

  bool attacked(int sq, bool byWhite) {
    final r = sq ~/ 8, c = sq % 8;
    String p(String t) => byWhite ? t.toUpperCase() : t;
    final pr = r + (byWhite ? 1 : -1);
    if (_at(pr, c - 1) == p('p') || _at(pr, c + 1) == p('p')) return true;
    if (_knight.any((d) => _at(r + d[0], c + d[1]) == p('n'))) return true;
    for (final d in [..._diag, ..._orth]) {
      final slider = p(d[0] != 0 && d[1] != 0 ? 'b' : 'r');
      for (var i = 1; i < 8; i++) {
        final s = _at(r + d[0] * i, c + d[1] * i);
        if (s == null) break;
        if (s == '') continue;
        if (s == slider || s == p('q') || (i == 1 && s == p('k'))) return true;
        break;
      }
    }
    return false;
  }

  /// Squares of the pieces giving check.
  List<int> checkers() {
    final king = board.indexOf(white ? 'K' : 'k');
    final other = Position(board, !white, '', -1, 0);
    return [
      for (var i = 0; i < 64; i++)
        if (other._pseudo(i).any((m) => m.to == king)) i
    ];
  }

  bool get inCheck => attacked(board.indexOf(white ? 'K' : 'k'), !white);

  List<Move> _pseudo(int from) {
    final piece = board[from];
    if (piece == '' || isWhite(piece) != white) return const [];
    final out = <Move>[];
    final r = from ~/ 8, c = from % 8, t = piece.toLowerCase();
    bool enemy(String s) => s != '' && isWhite(s) != white;
    if (t == 'p') {
      final dir = white ? -1 : 1;
      void add(int to) {
        if (to ~/ 8 == (white ? 0 : 7)) {
          for (final x in ['q', 'r', 'b', 'n']) {
            out.add(Move(from, to, x));
          }
        } else {
          out.add(Move(from, to));
        }
      }

      if (_at(r + dir, c) == '') {
        add(from + dir * 8);
        if (r == (white ? 6 : 1) && _at(r + 2 * dir, c) == '') add(from + dir * 16);
      }
      for (final dc in [-1, 1]) {
        final s = _at(r + dir, c + dc);
        final to = from + dir * 8 + dc;
        if (s != null && (enemy(s) || to == ep)) add(to);
      }
      return out;
    }
    final leaper = t == 'n' || t == 'k';
    final dirs = switch (t) {
      'n' => _knight,
      'b' => _diag,
      'r' => _orth,
      _ => [..._diag, ..._orth],
    };
    for (final d in dirs) {
      for (var i = 1; i < (leaper ? 2 : 8); i++) {
        final s = _at(r + d[0] * i, c + d[1] * i);
        if (s == null || (s != '' && !enemy(s))) break;
        out.add(Move(from, (r + d[0] * i) * 8 + c + d[1] * i));
        if (s != '') break;
      }
    }
    final home = white ? 60 : 4;
    if (t == 'k' && from == home && !inCheck) {
      final rook = white ? 'R' : 'r';
      if (castle.contains(white ? 'K' : 'k') &&
          board[home + 1] == '' && board[home + 2] == '' &&
          board[home + 3] == rook && !attacked(home + 1, !white)) {
        out.add(Move(from, home + 2));
      }
      if (castle.contains(white ? 'Q' : 'q') &&
          board[home - 1] == '' && board[home - 2] == '' && board[home - 3] == '' &&
          board[home - 4] == rook && !attacked(home - 1, !white)) {
        out.add(Move(from, home - 2));
      }
    }
    return out;
  }

  Position apply(Move m) {
    final b = [...board];
    final piece = b[m.from], t = piece.toLowerCase();
    var reset = t == 'p' || b[m.to] != '';
    b[m.to] = m.promo == '' ? piece : (white ? m.promo.toUpperCase() : m.promo);
    b[m.from] = '';
    if (t == 'p' && m.to == ep) b[m.to + (white ? 8 : -8)] = '';
    if (t == 'k' && (m.to - m.from).abs() == 2) {
      final rf = m.to > m.from ? m.from + 3 : m.from - 4;
      b[(m.from + m.to) ~/ 2] = b[rf];
      b[rf] = '';
    }
    var rights = castle;
    const lost = {60: 'KQ', 63: 'K', 56: 'Q', 4: 'kq', 7: 'k', 0: 'q'};
    for (final sq in [m.from, m.to]) {
      for (final x in (lost[sq] ?? '').split('')) {
        rights = rights.replaceAll(x, '');
      }
    }
    final next = t == 'p' && (m.to - m.from).abs() == 16 ? (m.from + m.to) ~/ 2 : -1;
    return Position(b, !white, rights, next, reset ? 0 : half + 1);
  }

  List<Move> legal([int? from]) => [
        for (var i = from ?? 0; i <= (from ?? 63); i++)
          for (final m in _pseudo(i))
            if (_safe(m)) m
      ];

  bool _safe(Move m) {
    final n = apply(m);
    return !n.attacked(n.board.indexOf(white ? 'K' : 'k'), !white);
  }

  /// FIDE repetition key: en passant counts only if it can really be played.
  String get key {
    final canEp = ep >= 0 && legal().any((m) => m.to == ep && board[m.from].toLowerCase() == 'p');
    return '${board.join(',')}|$white|$castle|${canEp ? ep : -1}';
  }

  bool cannotWin(bool w) {
    final side = [for (final p in board) if (p != '' && isWhite(p) == w) p.toLowerCase()];
    final other = board.where((p) => p != '' && isWhite(p) != w).length;
    return side.length == 1 || (side.length == 2 && other == 1 && side.any('nb'.contains));
  }

  bool get deadMaterial {
    final rest = [
      for (var i = 0; i < 64; i++)
        if (board[i] != '' && board[i].toLowerCase() != 'k') i
    ];
    if (rest.isEmpty) return true;
    if (rest.length == 1 && 'nb'.contains(board[rest[0]].toLowerCase())) return true;
    return rest.every((i) => board[i].toLowerCase() == 'b') &&
        rest.map((i) => (i ~/ 8 + i % 8) % 2).toSet().length == 1;
  }
}

class Game {
  Game([this.start = startFen]) : history = [Position.fen(start)] {
    _keys.add(pos.key);
  }
  final String start;
  final List<Position> history;
  final moves = <Move>[];
  final _keys = <String>[];
  Position get pos => history.last;

  void play(Move m) {
    history.add(pos.apply(m));
    moves.add(m);
    _keys.add(pos.key);
  }

  void undo() {
    if (moves.isEmpty) return;
    history.removeLast();
    moves.removeLast();
    _keys.removeLast();
  }

  String? get result {
    if (pos.legal().isEmpty) {
      if (!pos.inCheck) return 'Hòa: hết nước đi';
      return pos.white ? 'Đen thắng: chiếu hết' : 'Trắng thắng: chiếu hết';
    }
    if (_keys.where((k) => k == _keys.last).length >= 3) return 'Hòa: lặp thế 3 lần';
    if (pos.half >= 100) return 'Hòa: luật 50 nước';
    if (pos.deadMaterial) return 'Hòa: không đủ quân chiếu hết';
    return null;
  }
}
