import 'chess.dart';

String sq(int i) => '${'abcdefgh'[i % 8]}${8 - i ~/ 8}';

String toFen(Game g) {
  final p = g.pos;
  final rows = [
    for (var r = 0; r < 8; r++)
      p.board
          .sublist(r * 8, r * 8 + 8)
          .map((s) => s == '' ? '1' : s)
          .join()
          .replaceAllMapped(RegExp('1+'), (m) => '${m[0]!.length}')
  ];
  final f = g.start.split(' ');
  final number = int.parse(f[5]) + (g.moves.length + (f[1] == 'b' ? 1 : 0)) ~/ 2;
  final castle = p.castle.replaceAll('-', '');
  return '${rows.join('/')} ${p.white ? 'w' : 'b'} ${castle.isEmpty ? '-' : castle} '
      '${p.ep < 0 ? '-' : sq(p.ep)} ${p.half} $number';
}

/// SAN without the check/mate suffix.
String san(Position p, Move m) {
  final t = p.board[m.from].toUpperCase();
  if (t == 'K' && (m.to - m.from).abs() == 2) return m.to > m.from ? 'O-O' : 'O-O-O';
  final x = p.board[m.to] != '' || (t == 'P' && m.to == p.ep) ? 'x' : '';
  var head = t == 'P' ? (x == '' ? '' : sq(m.from)[0]) : t;
  if (t != 'P') {
    final rivals = p.legal().where(
        (o) => o.to == m.to && o.from != m.from && p.board[o.from] == p.board[m.from]);
    if (rivals.isNotEmpty) {
      head += !rivals.any((o) => o.from % 8 == m.from % 8)
          ? sq(m.from)[0]
          : !rivals.any((o) => o.from ~/ 8 == m.from ~/ 8)
              ? sq(m.from)[1]
              : sq(m.from);
    }
  }
  return '$head$x${sq(m.to)}${m.promo == '' ? '' : '=${m.promo.toUpperCase()}'}';
}

String toPgn(Game g, String? over) {
  final result = over == null
      ? '*'
      : over.startsWith('Trắng')
          ? '1-0'
          : over.startsWith('Đen')
              ? '0-1'
              : '1/2-1/2';
  final out = StringBuffer('[Event "FxnChess"]\n[Result "$result"]\n');
  if (g.start != startFen) out.write('[SetUp "1"]\n[FEN "${g.start}"]\n');
  out.write('\n');
  var number = int.parse(g.start.split(' ')[5]);
  for (var i = 0; i < g.moves.length; i++) {
    final p = g.history[i], next = g.history[i + 1];
    if (p.white) out.write('$number. ');
    if (!p.white && i == 0) out.write('$number... ');
    final mark = !next.inCheck ? '' : next.legal().isEmpty ? '#' : '+';
    out.write('${san(p, g.moves[i])}$mark ');
    if (!p.white) number++;
  }
  return '$out$result';
}

Game _fromFen(String fen) {
  final f = fen.trim().split(RegExp(r'\s+'));
  if (f.length == 4) f.addAll(['0', '1']);
  final rows = f[0].split('/');
  if (f.length != 6 || rows.length != 8 || !RegExp(r'^[pnbrqkPNBRQK1-8/]+$').hasMatch(f[0])) {
    throw const FormatException('FEN');
  }
  int.parse(f[5]);
  final p = Position.fen(f.join(' '));
  if (p.board.length != 64 ||
      p.board.where((s) => s == 'K').length != 1 ||
      p.board.where((s) => s == 'k').length != 1 ||
      p.attacked(p.board.indexOf(p.white ? 'k' : 'K'), p.white)) {
    throw const FormatException('FEN');
  }
  return Game(f.join(' '));
}

/// Accepts a FEN or a PGN. Throws FormatException on bad input.
Game parseGame(String text) {
  if ('/'.allMatches(text.trim().split(' ').first).length == 7) return _fromFen(text);
  final fen = RegExp(r'\[FEN "([^"]+)"\]').firstMatch(text)?[1];
  final g = fen == null ? Game() : _fromFen(fen);
  var body = text.replaceAll(RegExp(r'\[[^\]]*\]|\{[^}]*\}|;[^\n]*|\$\d+'), ' ');
  final variation = RegExp(r'\([^()]*\)');
  while (variation.hasMatch(body)) {
    body = body.replaceAll(variation, ' ');
  }
  body = body.replaceAll(RegExp(r'1-0|0-1|1/2-1/2|\*|\d+\.+'), ' ');
  for (var token in body.split(RegExp(r'\s+'))) {
    token = token.replaceAll(RegExp(r'[+#!?]'), '').replaceAll('0', 'O');
    if (token.isEmpty) continue;
    final found = g.pos.legal().where((m) =>
        (token.startsWith('O') || token.contains(sq(m.to))) && san(g.pos, m) == token);
    if (found.isEmpty) throw FormatException('PGN: $token');
    g.play(found.first);
  }
  if (g.moves.isEmpty && fen == null) throw const FormatException('PGN');
  return g;
}

int sqIndex(String s) => (8 - int.parse(s[1])) * 8 + s.codeUnitAt(0) - 97;
