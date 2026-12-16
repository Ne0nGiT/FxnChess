import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'analysis.dart';
import 'bot_picker.dart';
import 'bots.dart';
import 'chess.dart';
import 'clock.dart';
import 'engine.dart';
import 'import_page.dart';
import 'memes.dart';
import 'online_page.dart';
import 'pgn.dart';
import 'profile_page.dart';
import 'puzzle_page.dart';
import 'review_page.dart';
import 'shell.dart';
import 'shop_page.dart';
import 'skins.dart';
import 'store.dart';
import 'vfx.dart';
import 'sfx.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await store.load();
  sfxEnabled = store.sound;
  await initAudio();
  runApp(const FxnChess());
}


class FxnChess extends StatefulWidget {
  const FxnChess({super.key});
  @override
  State<FxnChess> createState() => _AppState();
}

class _AppState extends State<FxnChess> {
  ThemeMode mode = ThemeMode.values[store.theme];
  ThemeData _theme(Brightness b) =>
      ThemeData(colorSchemeSeed: const Color(0xFF3D6B86), brightness: b);

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'FxnChess',
        debugShowCheckedModeBanner: false,
        theme: _theme(Brightness.light),
        darkTheme: _theme(Brightness.dark),
        themeMode: mode,
        home: Shell(
          onTheme: (dark) => setState(() {
            mode = dark ? ThemeMode.light : ThemeMode.dark;
            store.theme = mode.index;
            store.save();
          }),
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

  ChessClock clock = ChessClock();
  final queue = <Move>[];
  final tick = ValueNotifier(0);
  Timer? ticker;
  String? flagged;
  Engine get engine => sharedEngine;
  bool rated = true, showEval = false;
  Eval? eval;
  String evalKey = '';
  bool mate = false; // checkmate animation is showing
  int? viewPly; // browsing an earlier position
  (int, int)? hint;
  String taken = ''; // piece just captured, for the fade-out
  String? bubble;
  Timer? bubbleTimer;
  bool get viewing => viewPly != null;
  String? sourcePgn; // keeps player names for review
  int owner = 0;
  late final AppLifecycleListener life;
  int botElo = 0, epoch = 0; // botElo 0 = two players
  bool botWhite = false, premoveWhite = true;
  bool get botTurn => botElo > 0 && game.pos.white == botWhite;
  bool isBot(bool white) => botElo > 0 && white == botWhite;
  String? get over => flagged ?? game.result;

  @override
  void initState() {
    super.initState();
    life = AppLifecycleListener(onInactive: _persist);
    _restore();
    openGame.addListener(_onOpenGame);
    newGameRequest.addListener(_onNewGame);
    // The tab may have been opened by a request made before this screen existed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _onOpenGame();
      _onNewGame();
    });
  }

  void _onOpenGame() {
    final pgn = openGame.value;
    if (pgn == null || !mounted) return;
    openGame.value = null;
    _loadSaved(pgn);
  }

  void _onNewGame() {
    if (!newGameRequest.value || !mounted) return;
    newGameRequest.value = false;
    _newGame();
  }

  void _restore() {
    final c = store.current;
    if (c == null) return;
    try {
      game = parseGame(c['pgn']);
      botElo = c['bot'];
      botWhite = c['white'];
      rated = c['rated'];
      owner = min(c['owner'] as int, store.profiles.length - 1);
      clock = ChessClock(Duration(seconds: c['base']), Duration(seconds: c['inc']))
        ..restore(c['left'][0], c['left'][1]);
      flipped = botElo > 0 && botWhite;
      if (clock.timed) {
        ticker = Timer.periodic(const Duration(milliseconds: 100), (_) => _tick());
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _botMove());
    } catch (_) {
      store.current = null;
    }
  }

  void _persist() {
    if (!store.persistent) return;
    final w = game.pos.white;
    store.current = over != null || game.moves.isEmpty
        ? null
        : {
            'pgn': toPgn(game, null),
            'bot': botElo,
            'white': botWhite,
            'rated': rated,
            'owner': owner,
            'base': clock.base.inSeconds,
            'inc': clock.inc.inSeconds,
            'left': [
              clock.remaining(true, w).inMilliseconds,
              clock.remaining(false, w).inMilliseconds,
            ],
          };
    store.save();
  }

  /// Saves a finished game and rates it. Returns the text for the result dialog.
  String _record(String result) {
    if (game.moves.isEmpty) return '';
    var note = '';
    final counted = botElo > 0 && rated;
    if (counted) {
      final score = result.startsWith('Hòa')
          ? .5
          : (botWhite != result.startsWith('Trắng') ? 1.0 : 0.0);
      final p = store.profiles[owner];
      final delta = p.record(botElo, score);
      note = '\nElo ${p.elo} (${delta >= 0 ? '+' : ''}$delta)';
      if (score == 1) {
        final reward = 20 + botElo ~/ 20;
        store.coins += reward;
        note += '\n+$reward xu';
      }
      rated = false;
    }
    store.addGame(botElo > 0 ? 'Máy $botElo · $result' : result, toPgn(game, result), counted);
    return note;
  }

  /// Leaving a rated game after both sides moved counts as a loss.
  void _abandon() {
    if (botElo > 0 && rated && over == null && game.moves.length >= 2) {
      _record('${botWhite ? 'Trắng' : 'Đen'} thắng: bỏ ván');
    }
  }

  Future<void> _openProfile() async {
    final pgn = await Navigator.push<String>(
        context, MaterialPageRoute(builder: (_) => const ProfilePage()));
    if (pgn != null && mounted) _loadSaved(pgn);
  }

  Future<void> _openPlay() =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => const OnlinePage()));

  Future<void> _openOnline() async {
    final pgn = await Navigator.push<String>(
        context, MaterialPageRoute(builder: (_) => ImportPage(engine)));
    if (pgn != null && mounted) _loadSaved(pgn);
  }

  void _loadSaved(String pgn) {
    final saved = parseGame(pgn);
    _abandon();
    botElo = 0;
    _load(saved, ChessClock());
    sourcePgn = pgn;
  }

  Future<void> _openShop() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const ShopPage()));
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    openGame.removeListener(_onOpenGame);
    newGameRequest.removeListener(_onNewGame);
    life.dispose();
    bubbleTimer?.cancel();
    ticker?.cancel();
    tick.dispose();
    engine.dispose();
    super.dispose();
  }

  void _load(Game g, ChessClock c) => setState(() {
        game = g;
        clock = c;
        selected = null;
        animate = false;
        flagged = null;
        queue.clear();
        epoch++;
        flipped = botElo > 0 && botWhite;
        ticker?.cancel();
        ticker = c.timed
            ? Timer.periodic(const Duration(milliseconds: 100), (_) => _tick())
            : null;
        rated = !showEval;
        sourcePgn = null;
        mate = false;
        viewPly = hint = bubble = null;
        taken = '';
        owner = store.active;
        _persist();
      });

  void _reset() {
    _load(Game(), ChessClock(clock.base, clock.inc));
    _botMove();
  }

  Future<T?> _pick<T>(String title, Map<String, T> options) => showDialog<T>(
        context: context,
        builder: (c) => SimpleDialog(title: Text(title), children: [
          for (final o in options.entries)
            SimpleDialogOption(onPressed: () => Navigator.pop(c, o.value), child: Text(o.key)),
        ]),
      );

  Future<void> _newGame() async {
    final elo = await pickBot(context);
    if (elo == null || !mounted) return;
    final color = elo == 0 ? false : await _pick('Bạn cầm quân', {'Trắng': false, 'Đen': true});
    if (color == null || !mounted) return;
    final t = await _pick('Thời gian', {for (final x in timeControls) x.$1: (x.$2, x.$3)});
    if (t == null || !mounted) return;
    _abandon();
    botElo = elo;
    botWhite = color;
    _load(Game(), ChessClock(Duration(minutes: t.$1), Duration(seconds: t.$2)));
    if (elo > 0) _say(sayLine('start'));
    _botMove();
  }

  Future<void> _botMove() async {
    if (!botTurn || over != null) return;
    final e = epoch, n = game.moves.length;
    bool stale() => !mounted || e != epoch || n != game.moves.length || over != null;
    var ms = 500 + Random().nextInt(1200);
    if (clock.timed) ms = min(ms, clock.remaining(botWhite, botWhite).inMilliseconds ~/ 30);
    try {
      final wait = Future<void>.delayed(Duration(milliseconds: ms));
      final move = await engine.choose(game, botElo);
      await wait;
      if (!stale()) await _commit(move, true);
    } catch (_) {
      if (!stale()) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Không chạy được Stockfish')));
      }
    }
  }

  void _undo() {
    setState(() {
      do {
        game.undo();
        clock.undo();
      } while (botTurn && game.moves.isNotEmpty);
      epoch++;
      selected = null;
      animate = false;
      flagged = null;
      mate = false;
      viewPly = hint = null;
      queue.clear();
      rated = false; // take-backs make the game unrated
      _persist();
    });
    _botMove();
  }

  void _tick() {
    if (over != null || !clock.running) return;
    tick.value++;
    final w = game.pos.white;
    if (clock.remaining(w, w) > Duration.zero) return;
    setState(() {
      flagged = game.pos.cannotWin(!w)
          ? 'Hòa: hết giờ, đối thủ không đủ quân'
          : '${w ? 'Đen' : 'Trắng'} thắng: đối thủ hết giờ';
      queue.clear();
    });
    _finish(flagged!);
  }

  List<String> get _virtual {
    final v = [...game.pos.board];
    for (final m in queue) {
      v[m.to] = v[m.from];
      v[m.from] = '';
    }
    return v;
  }

  bool _premove(int from, int to) {
    final p = _virtual[from];
    if (p == '' || isWhite(p) == game.pos.white || !reaches(p, from, to) || isBot(isWhite(p))) {
      return false;
    }
    setState(() {
      premoveWhite = isWhite(p);
      queue.add(Move(from, to));
      selected = null;
    });
    return true;
  }

  void _cancel() => setState(() {
        queue.clear();
        selected = null;
      });

  void _drop(int from, int to) {
    if (over != null) return;
    if (game.pos.legal(from).any((m) => m.to == to)) {
      _move(from, to, false);
    } else if (!_premove(from, to)) {
      setState(() => selected = null);
    }
  }

  void _tap(int i) {
    if (viewing) {
      setState(() => viewPly = null);
      return;
    }
    if (over != null) return;
    final s = selected, w = game.pos.white;
    if (!botTurn && s != null && game.pos.legal(s).any((m) => m.to == i)) {
      _move(s, i, true);
      return;
    }
    if (s != null && s != i && _premove(s, i)) return;
    bool own(String p, bool white) => p != '' && isWhite(p) == white;
    final mine = (!isBot(w) && own(game.pos.board[i], w)) ||
        (!isBot(!w) && own(_virtual[i], !w));
    setState(() {
      if (!mine) queue.clear();
      selected = mine && s != i ? i : null;
    });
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
                '${glyph[m.promo]}\uFE0E  ${const {'q': 'Hậu', 'r': 'Xe', 'b': 'Tượng', 'n': 'Mã'}[m.promo]}',
                style: const TextStyle(fontSize: 24, fontFamily: 'Pieces'),
              ),
            ),
        ]),
      );
    }
    if (move == null || !mounted || over != null) return;
    await _commit(move, slide);
  }

  Future<void> _commit(Move m, bool slide) async {
    final g = game, pos = g.pos, t = pos.board[m.from].toLowerCase();
    if (clock.running && clock.remaining(pos.white, pos.white) == Duration.zero) {
      _tick();
      return;
    }
    final capture = pos.board[m.to] != '' || (t == 'p' && m.to == pos.ep);
    setState(() {
      clock.press(pos.white);
      g.play(m);
      sourcePgn = null;
      selected = null;
      animate = slide;
      taken = pos.board[m.to];
      viewPly = hint = null;
      _persist();
    });
    final result = over;
    if (result == null) _react(pos.white, capture, g.pos.inCheck);
    if (result != null) return _finish(result);
    playSfx(g.pos.inCheck
        ? 'check'
        : t == 'k' && (m.to - m.from).abs() == 2
            ? 'castle'
            : capture
                ? 'capture'
                : 'move');
    _botMove();
    if (queue.isEmpty || g.pos.white != premoveWhite) return;
    final next = queue.removeAt(0), n = g.moves.length;
    await Future.delayed(const Duration(milliseconds: 200));
    if (!mounted || g != game || n != g.moves.length || over != null) return;
    final legal = g.pos.legal(next.from).where((x) => x.to == next.to);
    if (legal.isEmpty) return _cancel();
    await _commit(legal.first, true); // first promotion option is the queen
  }

  Future<void> _finish(String result) async {
    clock.stop();
    queue.clear();
    playSfx('end');
    final note = _record(result);
    var verdict = 'Ván cờ kết thúc';
    if (botElo > 0) {
      final botWon = result.startsWith(botWhite ? 'Trắng' : 'Đen');
      final drawn = result.startsWith('Hòa');
      verdict = drawn ? 'Hòa' : (botWon ? 'Thua cuộc' : 'Chiến thắng 🎉');
      _say(sayLine(drawn ? 'draw' : (botWon ? 'win' : 'defeat')));
    }
    final animated = result.endsWith(': chiếu hết') && store.vfx != 'v_none';
    if (animated) setState(() => mate = true);
    await Future.delayed(Duration(milliseconds: animated ? 2600 : 250));
    if (!mounted || over != result) return;
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(verdict),
        content: Text('$result$note'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Xem bàn cờ')),
          TextButton(
              onPressed: () {
                Navigator.pop(c);
                _review();
              },
              child: const Text('Phân tích')),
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

  void _react(bool moverWhite, bool capture, bool check) {
    if (botElo == 0 || Random().nextDouble() > .6) return;
    final byBot = isBot(moverWhite);
    final key = check ? (byBot ? 'check' : null) : (capture ? (byBot ? 'gloat' : 'lose') : null);
    if (key != null) _say(sayLine(key));
  }

  void _say(String text) {
    bubbleTimer?.cancel();
    setState(() => bubble = text);
    bubbleTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => bubble = null);
    });
  }

  Future<void> _hint() async {
    if (over != null || viewing || botTurn) return;
    if (botElo > 0 && rated) {
      setState(() {
        rated = false;
        _persist();
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Dùng gợi ý: ván này không tính Elo')));
    }
    final e0 = epoch, n = game.moves.length;
    try {
      final best = (await engine.analyse(game, n, 500)).best;
      if (mounted && best.length >= 4 && e0 == epoch && n == game.moves.length) {
        setState(() => hint = (sqIndex(best.substring(0, 2)), sqIndex(best.substring(2, 4))));
      }
    } catch (_) {
      // No engine, no hint.
    }
  }

  Future<void> _resign() async {
    if (over != null || game.moves.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Đầu hàng?'),
        content: Text(botElo > 0 && rated ? 'Ván này tính Elo, bạn sẽ bị tính thua.' : 'Bạn chắc chắn chứ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Hủy')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Đầu hàng')),
        ],
      ),
    );
    if (ok != true || !mounted || over != null) return;
    final loserWhite = botElo > 0 ? !botWhite : game.pos.white;
    setState(() => flagged = '${loserWhite ? 'Đen' : 'Trắng'} thắng: ${loserWhite ? 'Trắng' : 'Đen'} đầu hàng');
    _finish(flagged!);
  }

  Future<void> _openPuzzles() => Navigator.push(
      context, MaterialPageRoute(builder: (_) => const PuzzlePage()));

  Future<void> _updateEval(String key) async {
    try {
      final value = await engine.analyse(game, game.moves.length);
      if (mounted && key == evalKey) setState(() => eval = value);
    } catch (_) {
      // The bot path already reports engine failures.
    }
  }

  void _toggleEval() {
    final unrate = !showEval && botElo > 0 && rated && over == null;
    setState(() {
      showEval = !showEval;
      eval = null;
      evalKey = '';
      if (unrate) rated = false;
      _persist();
    });
    if (unrate) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ván này không tính Elo nữa')));
    }
  }

  void _review() {
    if (botElo > 0 && rated && over == null) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đấu xong rồi mới phân tích được')));
      return;
    }
    final copy = Game(game.start);
    game.moves.forEach(copy.play);
    Navigator.push(context, MaterialPageRoute(builder: (_) => ReviewPage(copy, engine, pgn: sourcePgn)));
  }

  Future<void> _menu(String action) async {
    if (action == 'eval') return _toggleEval();
    if (action == 'theme') {
      widget.onTheme(Theme.of(context).brightness == Brightness.dark);
      return;
    }
    if (action == 'online') return _openOnline();
    if (action == 'play') return _openPlay();
    if (action == 'shop') return _openShop();
    if (action != 'load') {
      await Clipboard.setData(
          ClipboardData(text: action == 'fen' ? toFen(game) : toPgn(game, over)));
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã sao chép')));
      }
      return;
    }
    var input = '';
    final text = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Nhập FEN hoặc PGN'),
        content: TextField(maxLines: 6, onChanged: (v) => input = v),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, input), child: const Text('Nhập')),
        ],
      ),
    );
    if (text == null || text.trim().isEmpty || !mounted) return;
    try {
      final imported = parseGame(text);
      _abandon();
      botElo = 0;
      _load(imported, ChessClock());
    } catch (_) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('FEN/PGN không hợp lệ')));
    }
  }

  Widget _player(bool white) {
    final pos = viewing ? game.history[viewPly!] : game.pos, bot = isBot(white);
    final persona = bot ? botFor(botElo) : null;
    final name = persona != null
        ? '${persona.face} ${persona.name}'
        : (botElo > 0 ? store.profile.name : (white ? 'Trắng' : 'Đen'));
    final grabbed = lost(pos, !white).split('').map((t) => glyph[t]!).join();
    final diff = material(pos, white) - material(pos, !white);
    final theme = Theme.of(context);
    return ValueListenableBuilder(
      valueListenable: tick,
      builder: (context, _, __) {
        final active = clock.running && game.pos.white == white && over == null;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(children: [
            Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(width: 8),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: bot && bubble != null
                    ? Container(
                        key: ValueKey(bubble),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                            color: theme.colorScheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(12)),
                        child: Text(bubble!, maxLines: 1, overflow: TextOverflow.ellipsis),
                      )
                    : Text('$grabbed${diff > 0 ? '  +$diff' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontFamily: 'Pieces', fontSize: 16)),
              ),
            ),
            if (clock.timed)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: active
                        ? theme.colorScheme.primaryContainer
                        : theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8)),
                child: Text(clockText(clock.remaining(white, game.pos.white)),
                    style: theme.textTheme.titleMedium),
              ),
          ]),
        );
      },
    );
  }

  List<String> _sans = [];
  int _sansEpoch = -1;

  List<String> get sans {
    if (_sansEpoch != epoch || _sans.length > game.moves.length) {
      _sans = [];
      _sansEpoch = epoch;
    }
    while (_sans.length < game.moves.length) {
      final i = _sans.length, next = game.history[i + 1];
      _sans.add('${san(game.history[i], game.moves[i])}'
          '${next.inCheck ? (next.legal().isEmpty ? '#' : '+') : ''}');
    }
    return _sans;
  }

  Widget _moves() {
    final list = sans, n = list.length, cur = viewPly ?? n;
    void go(int ply) => setState(() => viewPly = ply >= n ? null : ply);
    return SizedBox(
      height: 36,
      child: Row(children: [
        IconButton(
            padding: EdgeInsets.zero,
            onPressed: cur > 0 ? () => go(cur - 1) : null,
            icon: const Icon(Icons.chevron_left)),
        Expanded(
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            reverse: true, // newest move stays in view
            itemCount: n,
            itemBuilder: (_, k) {
              final i = n - 1 - k, on = i + 1 == cur;
              return GestureDetector(
                onTap: () => go(i + 1),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: Center(
                    child: Text('${i.isEven ? '${i ~/ 2 + 1}. ' : ''}${list[i]}',
                        style: TextStyle(
                            fontWeight: on ? FontWeight.bold : FontWeight.normal,
                            color: on ? Theme.of(context).colorScheme.primary : null)),
                  ),
                ),
              );
            },
          ),
        ),
        IconButton(
            padding: EdgeInsets.zero,
            onPressed: cur < n ? () => go(cur + 1) : null,
            icon: const Icon(Icons.chevron_right)),
      ]),
    );
  }

  Widget _action(IconData icon, String label, VoidCallback? onTap, {Color? color}) {
    final off = onTap == null, c = off ? Theme.of(context).disabledColor : color;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: c),
          Text(label, style: TextStyle(fontSize: 11, color: c)),
        ]),
      ),
    );
  }

  Widget _board() => LayoutBuilder(builder: (context, box) {
        final s = box.maxWidth / 8, done = over != null || viewing;
        final pos = viewing ? game.history[viewPly!] : game.pos;
        final upto = viewPly ?? game.moves.length;
        final last = upto == 0 ? null : game.moves[upto - 1];
        final targets = selected == null ? <int>{} : {for (final m in pos.legal(selected)) m.to};
        final check = pos.inCheck ? pos.board.indexOf(pos.white ? 'K' : 'k') : -1;
        final checkers = mate && !viewing && check >= 0 ? pos.checkers() : const <int>[];
        final attacker = checkers.contains(last?.to) ? last!.to : checkers.firstOrNull;
        final slide = <int, int>{};
        if (animate && !viewing && last != null) {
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
          var color = Color((i ~/ 8 + i % 8).isEven ? boardTheme.light : boardTheme.dark);
          if (i == last?.from || i == last?.to) {
            color = Color.alphaBlend(const Color(0x66E8C547), color);
          }
          if (i == selected) color = Color.alphaBlend(const Color(0x8833A06F), color);
          final h = hint;
          if (h != null && (i == h.$1 || i == h.$2)) {
            color = Color.alphaBlend(const Color(0x88F5B301), color);
          }
          if (queue.any((m) => m.from == i || m.to == i)) {
            color = Color.alphaBlend(const Color(0x99B0468C), color);
          }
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
          if (p == '' || (attacker != null && (i == attacker || i == check))) {
            return const SizedBox.expand();
          }
          final white = isWhite(p);
          final view = SizedBox(
            width: s,
            height: s,
            child: ColoredBox(
              color: Colors.transparent,
              child: Center(child: pieceText(p, s * .76)),
            ),
          );
          Widget w = Draggable<int>(
            data: i,
            maxSimultaneousDrags: done || isBot(white) ? 0 : 1,
            onDragStarted: () => setState(() => selected = i),
            feedback: Material(type: MaterialType.transparency, child: view),
            childWhenDragging: const SizedBox.expand(),
            child: view,
          );
          w = AnimatedScale(
              scale: i == selected ? 1.14 : 1.0,
              duration: const Duration(milliseconds: 120),
              child: w);
          final from = slide[i];
          if (from != null) {
            w = TweenAnimationBuilder<Offset>(
              key: ValueKey("slide${game.moves.length}"),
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
        return Stack(clipBehavior: Clip.none, children: [
          for (var i = 0; i < 64; i++) place(i, square(i)),
          if (animate && !viewing && taken != '' && last != null)
            place(
              last.to,
              IgnorePointer(
                child: TweenAnimationBuilder<double>(
                  key: ValueKey('ghost${game.moves.length}'),
                  tween: Tween(begin: 1, end: 0),
                  duration: const Duration(milliseconds: 260),
                  builder: (_, v, child) =>
                      Opacity(opacity: v, child: Transform.scale(scale: .6 + .4 * v, child: child)),
                  child: Center(child: pieceText(taken, s * .76)),
                ),
              ),
            ),
          for (final i in order)
            place(
              i,
              DragTarget<int>(
                onAcceptWithDetails: (d) => _drop(d.data, i),
                builder: (_, __, ___) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _tap(i),
                  onSecondaryTap: _cancel,
                  child: piece(i),
                ),
              ),
              key: ValueKey(i),
            ),
          if (attacker != null)
            Positioned.fill(
              child: IgnorePointer(
                child: MateVfx(
                  id: store.vfx,
                  size: s,
                  from: at(attacker),
                  to: at(check),
                  attacker: pos.board[attacker],
                  king: pos.board[check],
                ),
              ),
            ),
        ]);
      });

  @override
  Widget build(BuildContext context) {
    final key = '$epoch:${game.moves.length}';
    if (showEval && key != evalKey) {
      evalKey = key;
      _updateEval(key);
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final status = viewing
        ? 'Đang xem lại · chạm bàn cờ để quay về'
        : over ??
        (botTurn ? 'Máy đang nghĩ…' : null) ??
        '${game.pos.white ? 'Trắng' : 'Đen'} đi${game.pos.inCheck ? ' (đang bị chiếu)' : ''}';
    return Scaffold(
      appBar: AppBar(title: const Text('FxnChess'), actions: [
        IconButton(tooltip: 'Phân tích', icon: const Icon(Icons.insights), onPressed: _review),
        PopupMenuButton<String>(
          onSelected: _menu,
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'theme', child: Text('Đổi giao diện sáng/tối')),
            PopupMenuItem(value: 'eval', child: Text('Bật/tắt thanh lợi thế')),
            PopupMenuItem(value: 'online', child: Text('Tải ván Chess.com/Lichess')),
            PopupMenuItem(value: 'shop', child: Text('Cửa hàng')),
            PopupMenuItem(value: 'play', child: Text('Chơi online')),
            PopupMenuItem(value: 'fen', child: Text('Sao chép FEN')),
            PopupMenuItem(value: 'pgn', child: Text('Sao chép PGN')),
            PopupMenuItem(value: 'load', child: Text('Nhập FEN/PGN')),
          ],
        ),
      ]),
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          final wide = box.maxWidth > box.maxHeight;
          final controls = Column(mainAxisSize: MainAxisSize.min, children: [
            Text(status,
                style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Wrap(spacing: 4, runSpacing: 4, alignment: WrapAlignment.spaceEvenly, children: [
              _action(Icons.public, 'Online', _openPlay, color: Theme.of(context).colorScheme.tertiary),
              _action(Icons.add_circle_outline, 'Ván mới', _newGame),
              _action(Icons.swap_vert, 'Lật bàn', () => setState(() {
                    flipped = !flipped;
                    animate = false;
                  })),
              _action(Icons.lightbulb_outline, 'Gợi ý', botTurn || over != null ? null : _hint),
              _action(Icons.flag_outlined, 'Đầu hàng',
                  over != null || game.moves.isEmpty ? null : _resign),
              _action(Icons.undo, 'Đi lại', game.moves.isEmpty ? null : _undo),
            ]),
            SoundPanel(), // not const: must rebuild after visiting the shop
          ]);
          return Flex(direction: wide ? Axis.horizontal : Axis.vertical, children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Column(children: [
                  if (showEval) EvalBar(eval),
                  _player(flipped),
                  Expanded(child: Center(child: AspectRatio(aspectRatio: 1, child: _board()))),
                  _player(!flipped),
                  _moves(),
                ]),
              ),
            ),
            SizedBox(
              width: wide ? 240 : null,
              child: SingleChildScrollView(padding: const EdgeInsets.all(12), child: controls),
            ),
          ]);
        }),
      ),
    );
  }
}
