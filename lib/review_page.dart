import 'package:flutter/material.dart';
import 'analysis.dart';
import 'chess.dart';
import 'engine.dart';
import 'pgn.dart';

const glyph = {'k': '♚', 'q': '♛', 'r': '♜', 'b': '♝', 'n': '♞', 'p': '♟'};

class EvalBar extends StatelessWidget {
  const EvalBar(this.eval, {super.key});
  final Eval? eval;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          SizedBox(width: 64, child: Text(eval?.text ?? '…')),
          Expanded(
            child: LinearProgressIndicator(
              minHeight: 12,
              value: winChance(eval?.cp ?? 0) / 100,
              color: const Color(0xFFF2F2F2),
              backgroundColor: const Color(0xFF33363A),
            ),
          ),
        ]),
      );
}

class ReviewPage extends StatefulWidget {
  const ReviewPage(this.game, this.engine, {super.key});
  final Game game;
  final Engine engine;
  @override
  State<ReviewPage> createState() => _ReviewState();
}

class _ReviewState extends State<ReviewPage> {
  final evals = <Eval>[];
  final marks = <Mark>[];
  int ply = 0;
  bool failed = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    final g = widget.game, n = g.moves.length;
    try {
      for (var i = 0; i <= n; i++) {
        final drawn = i == n && (g.result?.startsWith('Hòa') ?? false);
        final e = drawn ? const Eval() : await widget.engine.analyse(g, i, 400);
        if (!mounted) return;
        setState(() {
          evals.add(e);
          if (i > 0) {
            marks.add(classify(g.history[i - 1], g.moves[i - 1], evals[i - 1], e,
                i > 1 ? marks[i - 2] : null));
          }
        });
      }
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  String _accuracy(bool white) {
    final g = widget.game;
    final all = [
      for (var i = 0; i < marks.length; i++)
        if (g.history[i].white == white) accuracy(winLoss(white, evals[i], evals[i + 1]))
    ];
    return all.isEmpty ? '–' : '${(all.reduce((a, b) => a + b) / all.length).toStringAsFixed(1)}%';
  }

  Widget _board(Position p, Move? last) => AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(
          builder: (context, box) => GridView.count(
            crossAxisCount: 8,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var i = 0; i < 64; i++)
                ColoredBox(
                  color: i == last?.from || i == last?.to
                      ? const Color(0xFFC9C27A)
                      : Color((i ~/ 8 + i % 8).isEven ? 0xFFDEE3E6 : 0xFF7B98A8),
                  child: Center(
                    child: Text(
                      glyph[p.board[i].toLowerCase()] ?? '',
                      style: TextStyle(
                        fontFamily: 'Pieces',
                        fontSize: box.maxWidth / 8 * .76,
                        height: 1,
                        color: isWhite(p.board[i]) ? Colors.white : const Color(0xFF17191C),
                        shadows: const [Shadow(blurRadius: 2, color: Color(0xFF777777))],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );

  Widget _info() {
    if (failed) return const Text('Không chạy được Stockfish');
    if (ply == 0) return const Text('Vị trí đầu ván');
    final g = widget.game, p = g.history[ply - 1], m = g.moves[ply - 1];
    final mark = ply <= marks.length ? marks[ply - 1] : null;
    var hint = '';
    if (mark != null && uci(m) != evals[ply - 1].best) {
      final best = p.legal().where((x) => uci(x) == evals[ply - 1].best);
      if (best.isNotEmpty) hint = 'Tốt nhất: ${san(p, best.first)}';
    }
    return Column(children: [
      Text('${(ply + 1) ~/ 2}${p.white ? '.' : '...'} ${san(p, m)}  ${mark?.label ?? '…'}',
          style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: mark == null ? null : Color(mark.color))),
      Text(hint),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.game, n = g.moves.length;
    Widget nav(IconData icon, int to) => IconButton.filledTonal(
        onPressed: to == ply || to < 0 || to > n ? null : () => setState(() => ply = to),
        icon: Icon(icon));
    return Scaffold(
      appBar: AppBar(title: const Text('Phân tích ván')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(children: [
            if (!failed && evals.length <= n) LinearProgressIndicator(value: evals.length / (n + 1)),
            Text('Độ chính xác · Trắng ${_accuracy(true)} · Đen ${_accuracy(false)}'),
            EvalBar(ply < evals.length ? evals[ply] : null),
            Expanded(child: Center(child: _board(g.history[ply], ply > 0 ? g.moves[ply - 1] : null))),
            _info(),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              nav(Icons.first_page, 0),
              nav(Icons.chevron_left, ply - 1),
              nav(Icons.chevron_right, ply + 1),
              nav(Icons.last_page, n),
            ]),
          ]),
        ),
      ),
    );
  }
}
