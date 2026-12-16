import 'dart:math';
import 'chess.dart';

typedef Bot = ({int elo, String name, String face});

const bots = <Bot>[
  (elo: 400, name: 'Mầm Non', face: '🐣'),
  (elo: 600, name: 'Cún Con', face: '🐶'),
  (elo: 800, name: 'Mèo Lười', face: '🐱'),
  (elo: 1000, name: 'Gấu Trúc', face: '🐼'),
  (elo: 1200, name: 'Thỏ Ranh', face: '🐰'),
  (elo: 1500, name: 'Cáo Già', face: '🦊'),
  (elo: 1800, name: 'Sói Xám', face: '🐺'),
  (elo: 2100, name: 'Đại Bàng', face: '🦅'),
  (elo: 2400, name: 'Rồng Lửa', face: '🐲'),
  (elo: 2700, name: 'Bóng Ma', face: '👻'),
  (elo: 3000, name: 'Cỗ Máy', face: '🤖'),
  (elo: 3200, name: 'Stockfish', face: '🐟'),
];

Bot botFor(int elo) => bots.firstWhere((b) => b.elo == elo, orElse: () => bots.last);

const _lines = {
  'start': ['Chào! Chơi thôi nào.', 'Sẵn sàng chưa?'],
  'lose': ['Ối, cú đó đau thật.', 'Hay đấy, nhưng đừng vội mừng.', 'Tớ sơ ý thôi!'],
  'gloat': ['Ngon ăn!', 'Cảm ơn quân nhé.', 'Đừng để mất quân nữa nha.'],
  'check': ['Chiếu nè!', 'Vua bạn đang run đó.', 'Coi chừng!'],
  'win': ['Ván này tớ thắng rồi!', 'GG, đấu tiếp nhé?'],
  'defeat': ['Bạn giỏi thật…', 'Tớ thua rồi, GG!', 'Lần sau tớ sẽ thắng.'],
  'draw': ['Hòa cũng được.', 'Cân tài cân sức!'],
};

String sayLine(String key) {
  final list = _lines[key]!;
  return list[Random().nextInt(list.length)];
}

const _value = {'p': 1, 'n': 3, 'b': 3, 'r': 5, 'q': 9};
const _initial = {'q': 1, 'r': 2, 'b': 2, 'n': 2, 'p': 8};

int material(Position p, bool white) => p.board
    .where((s) => s != '' && isWhite(s) == white)
    .fold(0, (sum, s) => sum + (_value[s.toLowerCase()] ?? 0));

/// Piece types of one side that are missing from the board, strongest first.
String lost(Position p, bool white) {
  final out = StringBuffer();
  for (final t in _initial.keys) {
    final have = p.board.where((s) => s != '' && s.toLowerCase() == t && isWhite(s) == white).length;
    for (var i = have; i < _initial[t]!; i++) {
      out.write(t);
    }
  }
  return out.toString();
}
