import 'dart:math';
import 'package:flutter/material.dart';
import 'chess.dart';
import 'engine.dart' show uci;
import 'online.dart';
import 'pgn.dart';
import 'skins.dart';
import 'store.dart';

/// Lichess puzzle (CC0 database) in the API's JSON shape.
class Puzzle {
  Puzzle(this.json)
      : id = json['puzzle']['id'],
        rating = json['puzzle']['rating'],
        solution = List<String>.from(json['puzzle']['solution']),
        themes = List<String>.from(json['puzzle']['themes'] ?? []);
  final Map<String, dynamic> json;
  final String id;
  final int rating;
  final List<String> solution, themes;

  /// The API's PGN ends with the opponent's last move; the solver moves next.
  Game start() => parseGame(json['game']['pgn']);

  static Map<String, dynamic> slim(Map<String, dynamic> j) => {
        'game': {'pgn': j['game']['pgn']},
        'puzzle': {
          for (final k in ['id', 'rating', 'solution', 'themes']) k: j['puzzle'][k]
        },
      };
}

class PuzzlePage extends StatefulWidget {
  const PuzzlePage({super.key});
  @override
  State<PuzzlePage> createState() => _PuzzleState();
}

class _PuzzleState extends State<PuzzlePage> {
  Puzzle? puzzle;
  Game game = Game();
  int step = 0, delta = 0;
  bool solverWhite = true, failed = false, solved = false, loading = false;
  int? selected, wrong, hint;
  String message = '';

  @override
  void initState() {
    super.initState();
    _next();
  }

  Puzzle? _pick() {
    for (final j in store.puzzles) {
      if (!store.done.contains(j['puzzle']['id'])) return Puzzle(j);
    }
    return null;
  }

  Future<void> _more() async {
    try {
      final known = {...store.done, ...store.puzzles.map((j) => j['puzzle']['id'])};
      for (final j in await fetchPuzzleBatch()) {
        if (!known.contains(j['puzzle']['id'])) store.puzzles.add(Puzzle.slim(j));
      }
      if (store.puzzles.length > 60) store.puzzles.removeRange(0, store.puzzles.length - 60);
      store.save();
    } catch (_) {
      // Offline: keep using the puzzles already saved.
    }
  }

  Future<void> _next() async {
    var p = _pick();
    if (p == null) {
      setState(() {
        loading = true;
        message = 'Đang tải câu đố…';
      });
      await _more();
      p = _pick();
    }
    if (!mounted) return;
    if (p == null) {
      setState(() {
        loading = false;
        message = 'Cần có mạng để tải câu đố';
      });
      return;
    }
    final Game g;
    try {
      g = p.start();
    } catch (_) {
      store.done.add(p.id);
      return _next();
    }
    setState(() {
      puzzle = p;
      game = g;
      solverWhite = g.pos.white;
      step = 0;
      failed = solved = loading = false;
      selected = wrong = hint = null;
      message = '';
    });
    if (store.puzzles.where((j) => !store.done.contains(j['puzzle']['id'])).length < 5) _more();
  }

  void _score(bool win) {
    final p = puzzle!;
    final expected = 1 / (1 + pow(10, (p.rating - store.puzzleRating) / 400));
    delta = (32 * ((win ? 1 : 0) - expected)).round();
    store.puzzleRating += delta;
    if (win) store.puzzleSolved++;
    store.done.add(p.id);
    if (store.done.length > 500) store.done.removeAt(0);
    store.puzzles.removeWhere((j) => j['puzzle']['id'] == p.id);
    store.save();
  }

  void _fail() {
    if (failed) return;
    failed = true;
    _score(false);
  }

  void _solve() {
    if (!failed) _score(true);
    setState(() {
      solved = true;
      hint = selected = wrong = null;
      message = failed ? 'Xong (không tính điểm)' : 'Chính xác! ${delta >= 0 ? '+' : ''}$delta';
    });
  }

  void _tap(int i) {
    final p = puzzle;
    if (p == null || solved || game.pos.white != solverWhite) return;
    final from = selected;
    final options =
        from == null ? <Move>[] : game.pos.legal(from).where((m) => m.to == i).toList();
    if (options.isEmpty) {
      setState(() {
        wrong = null;
        selected = game.pos.legal(i).isEmpty ? null : i;
      });
      return;
    }
    final move = options.firstWhere((m) => uci(m) == p.solution[step], orElse: () => options.first);
    final next = game.pos.apply(move);
    final mate = next.legal().isEmpty && next.inCheck;
    if (uci(move) != p.solution[step] && !mate) {
      _fail();
      setState(() {
        wrong = i;
        selected = null;
        message = 'Chưa đúng, thử lại';
      });
      return;
    }
    game.play(move);
    step++;
    if (mate || step >= p.solution.length) return _solve();
    setState(() {
      selected = wrong = hint = null;
      message = 'Đúng rồi!';
    });
    Future.delayed(const Duration(milliseconds: 450), () {
      if (!mounted || p != puzzle) return;
      game.play(game.pos.legal().firstWhere((m) => uci(m) == p.solution[step]));
      step++;
      step >= p.solution.length ? _solve() : setState(() {});
    });
  }

  Widget _board() => AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(builder: (context, box) {
          final s = box.maxWidth / 8, pos = game.pos;
          final last = game.moves.isEmpty ? null : game.moves.last;
          final targets = selected == null ? <int>{} : {for (final m in pos.legal(selected)) m.to};
          return GridView.count(
            crossAxisCount: 8,
            padding: EdgeInsets.zero,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var v = 0; v < 64; v++)
                Builder(builder: (_) {
                  final i = solverWhite ? v : 63 - v, piece = pos.board[i];
                  var color =
                      Color((i ~/ 8 + i % 8).isEven ? boardTheme.light : boardTheme.dark);
                  if (i == last?.from || i == last?.to) {
                    color = Color.alphaBlend(const Color(0x66E8C547), color);
                  }
                  if (i == selected) color = Color.alphaBlend(const Color(0x8833A06F), color);
                  if (i == hint) color = Color.alphaBlend(const Color(0x88F5B301), color);
                  if (i == wrong) color = const Color(0xFFD9605A);
                  return GestureDetector(
                    onTap: () => _tap(i),
                    child: ColoredBox(
                      color: color,
                      child: Stack(alignment: Alignment.center, children: [
                        if (piece != '') pieceText(piece, s * .76),
                        if (targets.contains(i))
                          Container(
                              width: s * .3,
                              height: s * .3,
                              decoration: const BoxDecoration(
                                  shape: BoxShape.circle, color: Color(0x55000000))),
                      ]),
                    ),
                  );
                }),
            ],
          );
        }),
      );

  @override
  Widget build(BuildContext context) {
    final p = puzzle, text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text('Câu đố · Elo ${store.puzzleRating}'), actions: [
        Padding(padding: const EdgeInsets.all(16), child: Text('Đã giải ${store.puzzleSolved}')),
      ]),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(children: [
            if (loading) const LinearProgressIndicator(),
            if (p != null) ...[
              Text('${solverWhite ? 'Trắng' : 'Đen'} đi · độ khó ${p.rating}', style: text.titleMedium),
              Text(p.themes.take(3).join(' · '), style: text.bodySmall),
            ],
            Expanded(child: Center(child: p == null ? const SizedBox() : _board())),
            Text(message, style: text.titleMedium),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              OutlinedButton.icon(
                  onPressed: p == null || solved
                      ? null
                      : () => setState(() {
                            final from = p.solution[step].substring(0, 2);
                            hint = sqIndex(from);
                          }),
                  icon: const Icon(Icons.lightbulb_outline),
                  label: const Text('Gợi ý')),
              FilledButton(
                  onPressed: loading
                      ? null
                      : () {
                          if (p != null && !solved) _fail();
                          _next();
                        },
                  child: Text(solved ? 'Câu tiếp' : 'Bỏ qua')),
            ]),
          ]),
        ),
      ),
    );
  }
}
