import 'package:flutter/material.dart';
import 'analysis.dart';
import 'chess.dart';
import 'engine.dart';
import 'online.dart';
import 'skins.dart';
import 'pgn.dart';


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
  const ReviewPage(this.game, this.engine, {this.pgn, super.key});
  final String? pgn;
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
  late final tags = {
    for (final m in RegExp(r'\[(\w+) "([^"]*)"\]').allMatches(widget.pgn ?? '')) m[1]!: m[2]!
  };
  final avatars = <bool, String>{}; // keyed by "is White"

  @override
  void initState() {
    super.initState();
    _run();
    _loadAvatars();
  }

  /// Only Chess.com has profile pictures; Lichess shows initials.
  Future<void> _loadAvatars() async {
    if (!(tags['Site']?.contains('Chess.com') ?? false)) return;
    for (final white in [true, false]) {
      final url = await fetchAvatar(tags[white ? 'White' : 'Black'] ?? '');
      if (!mounted) return;
      if (url != null) setState(() => avatars[white] = url);
    }
  }

  Widget _player(bool white) {
    final key = white ? 'White' : 'Black', side = white ? '⚪ Trắng' : '⚫ Đen';
    final tag = tags[key] ?? '', elo = tags['${key}Elo'], url = avatars[white];
    final name = tag.isEmpty || tag == '?' ? (white ? 'Trắng' : 'Đen') : tag;
    return Row(children: [
      CircleAvatar(
        radius: 16,
        foregroundImage: url == null ? null : NetworkImage(url),
        onForegroundImageError: url == null ? null : (_, __) {},
        child: Text(name[0].toUpperCase()),
      ),
      const SizedBox(width: 8),
      Expanded(
          child: Text(elo == null ? name : '$name ($elo)', overflow: TextOverflow.ellipsis)),
      Text(side),
    ]);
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
      if (marks.isNotEmpty && (ModalRoute.of(context)?.isCurrent ?? false)) _summary();
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  List<int> _plies(bool white) => [
        for (var i = 0; i < marks.length; i++)
          if (widget.game.history[i].white == white) i
      ];

  double? _average(bool white) {
    final all = [
      for (final i in _plies(white)) accuracy(winLoss(white, evals[i], evals[i + 1]))
    ];
    return all.isEmpty ? null : all.reduce((a, b) => a + b) / all.length;
  }

  String _accuracy(bool white) {
    final a = _average(white);
    return a == null ? '–' : '${a.toStringAsFixed(1)}%';
  }

  String _rating(bool white) =>
      _plies(white).length < 10 ? '–' : '~${estimateElo(_average(white)!)}';

  void _summary() {
    TableRow row(String label, String w, String b, [Color? color]) => TableRow(children: [
          for (final text in [label, w, b])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
            ),
        ]);
    String count(Mark k, bool white) => '${_plies(white).where((i) => marks[i] == k).length}';
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Tổng kết'),
        content: SingleChildScrollView(
          child: Table(columnWidths: const {0: FlexColumnWidth(2.4)}, children: [
            row('', 'Trắng', 'Đen'),
            row('Chính xác', _accuracy(true), _accuracy(false)),
            row('Elo ước tính', _rating(true), _rating(false)),
            for (final k in Mark.values)
              row(k.label, count(k, true), count(k, false), Color(k.color)),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Đóng'))],
      ),
    );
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
                      : Color((i ~/ 8 + i % 8).isEven ? boardTheme.light : boardTheme.dark),
                  child: p.board[i] == ''
                      ? null
                      : Center(child: pieceText(p.board[i], box.maxWidth / 8 * .76)),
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
      appBar: AppBar(title: const Text('Phân tích ván'), actions: [
        IconButton(
            tooltip: 'Tổng kết',
            icon: const Icon(Icons.summarize),
            onPressed: evals.length > n && marks.isNotEmpty ? _summary : null),
      ]),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(children: [
            if (!failed && evals.length <= n) LinearProgressIndicator(value: evals.length / (n + 1)),
            Text('Độ chính xác · Trắng ${_accuracy(true)} · Đen ${_accuracy(false)}'),
            EvalBar(ply < evals.length ? evals[ply] : null),
            _player(false),
            Expanded(child: Center(child: _board(g.history[ply], ply > 0 ? g.moves[ply - 1] : null))),
            _player(true),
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
