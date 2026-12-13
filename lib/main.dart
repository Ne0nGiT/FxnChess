import 'package:flutter/material.dart';
import 'chess.dart';

void main() => runApp(const FxnChess());

const _glyph = {'k': '♚', 'q': '♛', 'r': '♜', 'b': '♝', 'n': '♞', 'p': '♟'};

class FxnChess extends StatefulWidget {
  const FxnChess({super.key});
  @override
  State<FxnChess> createState() => _AppState();
}

class _AppState extends State<FxnChess> {
  ThemeMode mode = ThemeMode.system;
  ThemeData _theme(Brightness b) =>
      ThemeData(colorSchemeSeed: const Color(0xFF3D6B86), brightness: b);

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'FxnChess',
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        themeMode: mode,
        home: GamePage(
          onTheme: (dark) => setState(() => mode = dark ? ThemeMode.light : ThemeMode.dark),
        ),
      );
}

class GamePage extends StatefulWidget {
  const GamePage({super.key, required this.onTheme});
  final void Function(bool isDark) onTheme;
  @override
  State<GamePage> createState() => _GameState();
}

class _GameState extends State<GamePage> {
  Game game = Game();
  int? selected;
  bool flipped = false, animate = false;

  void _reset() => setState(() {
        game = Game();
        selected = null;
        animate = false;
      });

  void _tap(int i) {
    if (game.result != null) return;
    final s = selected;
    if (s != null && game.pos.legal(s).any((m) => m.to == i)) {
      _move(s, i, true);
    } else {
      final p = game.pos.board[i];
      setState(() => selected = p != '' && isWhite(p) == game.pos.white && s != i ? i : null);
    }
  }

  Future<void> _move(int from, int to, bool slide) async {
    final options = game.pos.legal(from).where((m) => m.to == to).toList();
    if (options.isEmpty) return;
    Move? move = options.first;
    if (options.length > 1) {
      move = await showDialog<Move>(
        context: context,
        builder: (c) => SimpleDialog(title: const Text('Phong cấp'), children: [
          for (final m in options)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, m),
              child: Text(
                '${_glyph[m.promo]}\uFE0E  ${const {'q': 'Hậu', 'r': 'Xe', 'b': 'Tượng', 'n': 'Mã'}[m.promo]}',
                style: const TextStyle(fontSize: 24),
              ),
            ),
        ]),
      );
    }
    if (move == null || !mounted) return;
    setState(() {
      game.play(move!);
      selected = null;
      animate = slide;
    });
    final result = game.result;
    if (result == null) return;
    await Future.delayed(const Duration(milliseconds: 250));
    if (!mounted || game.result != result) return;
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Ván cờ kết thúc'),
        content: Text(result),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Xem bàn cờ')),
          FilledButton(
            onPressed: () {
              Navigator.pop(c);
              _reset();
            },
            child: const Text('Ván mới'),
          ),
        ],
      ),
    );
  }

  Widget _board() => LayoutBuilder(builder: (context, box) {
        final s = box.maxWidth / 8, pos = game.pos;
        final last = game.moves.isEmpty ? null : game.moves.last;
        final targets = selected == null ? <int>{} : {for (final m in pos.legal(selected)) m.to};
        final check = pos.inCheck ? pos.board.indexOf(pos.white ? 'K' : 'k') : -1;
        final slide = <int, int>{};
        if (animate && last != null) {
          slide[last.to] = last.from;
          if (pos.board[last.to].toLowerCase() == 'k' && (last.to - last.from).abs() == 2) {
            slide[(last.from + last.to) ~/ 2] = last.to > last.from ? last.from + 3 : last.from - 4;
          }
        }
        Offset at(int i) {
          final v = flipped ? 63 - i : i;
          return Offset(v % 8 * s, v ~/ 8 * s);
        }

        Widget place(int i, Widget child, {Key? key}) => Positioned(
            key: key, left: at(i).dx, top: at(i).dy, width: s, height: s, child: child);

        Widget square(int i) {
          var color = (i ~/ 8 + i % 8).isEven ? const Color(0xFFDEE3E6) : const Color(0xFF7B98A8);
          if (i == last?.from || i == last?.to) {
            color = Color.alphaBlend(const Color(0x66E8C547), color);
          }
          if (i == selected) color = Color.alphaBlend(const Color(0x8833A06F), color);
          if (i == check) color = const Color(0xFFD9605A);
          return ColoredBox(
            color: color,
            child: targets.contains(i)
                ? Center(
                    child: Container(
                      width: pos.board[i] == '' ? s * .3 : s * .92,
                      height: pos.board[i] == '' ? s * .3 : s * .92,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: pos.board[i] == '' ? const Color(0x66000000) : null,
                        border: pos.board[i] == ''
                            ? null
                            : Border.all(color: const Color(0x66000000), width: s * .08),
                      ),
                    ),
                  )
                : null,
          );
        }

        Widget piece(int i) {
          final p = pos.board[i];
          if (p == '') return const SizedBox.expand();
          final white = isWhite(p);
          final view = SizedBox(
            width: s,
            height: s,
            child: ColoredBox(
              color: Colors.transparent,
              child: Center(
                child: Text(
                  '${_glyph[p.toLowerCase()]}\uFE0E',
                  style: TextStyle(
                    fontSize: s * .76,
                    height: 1,
                    color: white ? Colors.white : const Color(0xFF17191C),
                    shadows: [Shadow(blurRadius: 2, color: white ? Colors.black : Colors.white54)],
                  ),
                ),
              ),
            ),
          );
          Widget w = Draggable<int>(
            data: i,
            maxSimultaneousDrags: white == pos.white && game.result == null ? 1 : 0,
            onDragStarted: () => setState(() => selected = i),
            feedback: Material(type: MaterialType.transparency, child: view),
            childWhenDragging: const SizedBox.expand(),
            child: view,
          );
          final from = slide[i];
          if (from != null) {
            w = TweenAnimationBuilder<Offset>(
              key: ValueKey(game.moves.length),
              tween: Tween(begin: at(from) - at(i), end: Offset.zero),
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              builder: (_, o, child) => Transform.translate(offset: o, child: child),
              child: w,
            );
          }
          return w;
        }

        // Sliding pieces go last so they paint on top.
        final order = [for (var i = 0; i < 64; i++) if (!slide.containsKey(i)) i, ...slide.keys];
        return Stack(children: [
          for (var i = 0; i < 64; i++) place(i, square(i)),
          for (final i in order)
            place(
              i,
              DragTarget<int>(
                onAcceptWithDetails: (d) => _move(d.data, i, false),
                builder: (_, __, ___) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _tap(i),
                  child: piece(i),
                ),
              ),
              key: ValueKey(i),
            ),
        ]);
      });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final status = game.result ??
        '${game.pos.white ? 'Trắng' : 'Đen'} đi${game.pos.inCheck ? ' (đang bị chiếu)' : ''}';
    return Scaffold(
      appBar: AppBar(title: const Text('FxnChess'), actions: [
        IconButton(
          tooltip: 'Đổi giao diện sáng/tối',
          icon: Icon(dark ? Icons.light_mode : Icons.dark_mode),
          onPressed: () => widget.onTheme(dark),
        ),
      ]),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth > box.maxHeight;
          final controls = Column(mainAxisSize: MainAxisSize.min, children: [
            Text(status,
                style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.center, children: [
              FilledButton.icon(
                  onPressed: _reset, icon: const Icon(Icons.add), label: const Text('Ván mới')),
              OutlinedButton.icon(
                  onPressed: () => setState(() {
                        flipped = !flipped;
                        animate = false;
                      }),
                  icon: const Icon(Icons.swap_vert),
                  label: const Text('Lật bàn')),
              OutlinedButton.icon(
                  onPressed: game.moves.isEmpty
                      ? null
                      : () => setState(() {
                            game.undo();
                            selected = null;
                            animate = false;
                          }),
                  icon: const Icon(Icons.undo),
                  label: const Text('Đi lại')),
            ]),
          ]);
          return Flex(direction: wide ? Axis.horizontal : Axis.vertical, children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Center(child: AspectRatio(aspectRatio: 1, child: _board())),
              ),
            ),
            SizedBox(
              width: wide ? 240 : null,
              child: Padding(padding: const EdgeInsets.all(12), child: controls),
            ),
          ]);
        }),
      ),
    );
  }
}
