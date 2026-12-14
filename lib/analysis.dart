import 'dart:math';
import 'chess.dart';
import 'engine.dart';

/// Evaluation from White's point of view. Mate is stored as ±10000.
class Eval {
  const Eval({this.cp = 0, this.best = '', this.second});
  final int cp;
  final String best;
  final int? second;
  String get text => cp.abs() == 10000
      ? (cp > 0 ? '1-0 (M)' : '0-1 (M)')
      : '${cp > 0 ? '+' : ''}${(cp / 100).toStringAsFixed(1)}';
}

enum Mark {
  brilliant('!! Thiên tài', 0xFF1BADA6),
  great('! Tuyệt vời', 0xFF4F86C6),
  best('★ Tốt nhất', 0xFF5BA84A),
  excellent('Xuất sắc', 0xFF6FAE55),
  good('Tốt', 0xFF8A9A7B),
  inaccuracy('?! Thiếu chính xác', 0xFFD9A516),
  mistake('? Sai lầm', 0xFFDD7A1A),
  miss('✗ Bỏ lỡ', 0xFFD96A8B),
  blunder('?? Ngớ ngẩn', 0xFFD13B36);

  const Mark(this.label, this.color);
  final String label;
  final int color;
}

double winChance(int cp) => 100 / (1 + exp(-0.00368208 * cp));
double accuracy(double loss) =>
    (103.1668 * exp(-0.04354 * loss) - 3.1669).clamp(0, 100).toDouble();

/// Rough rating guess from accuracy; not Chess.com's formula.
int estimateElo(double acc) {
  const points = [(0, 100), (50, 400), (60, 700), (70, 1100), (80, 1600), (90, 2300), (95, 2700), (100, 3000)];
  for (var i = 1; i < points.length; i++) {
    final (a1, e1) = points[i];
    if (acc <= a1) {
      final (a0, e0) = points[i - 1];
      return ((e0 + (e1 - e0) * (acc - a0) / (a1 - a0)) / 50).round() * 50;
    }
  }
  return 3000;
}

/// Win chance lost by the player who moved.
double winLoss(bool white, Eval before, Eval after) {
  final sign = white ? 1 : -1;
  return max(0.0, winChance(sign * before.cp) - winChance(sign * after.cp));
}

const _value = {'p': 1, 'n': 3, 'b': 3, 'r': 5, 'q': 9, 'k': 0};

/// Does the move leave a piece where taking it wins at least two points?
bool sacrifices(Position p, Move m) {
  final piece = p.board[m.from].toLowerCase();
  if (piece == 'p' || piece == 'k') return false;
  final n = p.apply(m);
  final takes = n.legal().where((r) => r.to == m.to).toList();
  if (takes.isEmpty) return false;
  final net = _value[piece]! - (_value[p.board[m.to].toLowerCase()] ?? 0);
  final defended = takes.any((r) => n.apply(r).legal().any((x) => x.to == m.to));
  final cheapest = takes.map((r) => _value[n.board[r.from].toLowerCase()]!).reduce(min);
  return net - (defended ? cheapest : 0) >= 2;
}

Mark classify(Position p, Move m, Eval before, Eval after, Mark? previous) {
  final sign = p.white ? 1 : -1;
  final had = winChance(sign * before.cp), has = winChance(sign * after.cp);
  final loss = winLoss(p.white, before, after);
  final isBest = uci(m) == before.best;
  if (isBest || loss < 2) {
    if (has >= 40 && had < 95 && sacrifices(p, m)) return Mark.brilliant;
    final second = before.second;
    if (isBest && second != null && had - winChance(sign * second) >= 10) return Mark.great;
    return isBest ? Mark.best : Mark.excellent;
  }
  if (loss < 5) return Mark.good;
  final chance = previous == Mark.mistake || previous == Mark.blunder;
  if (chance && loss >= 10 && has >= 40) return Mark.miss;
  if (loss < 10) return Mark.inaccuracy;
  return loss < 20 ? Mark.mistake : Mark.blunder;
}
