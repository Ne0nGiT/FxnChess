import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:fxnchess/analysis.dart';
import 'package:fxnchess/bots.dart';
import 'package:fxnchess/chess.dart';
import 'package:fxnchess/puzzle_page.dart';
import 'package:fxnchess/engine.dart';
import 'package:fxnchess/main.dart';
import 'package:fxnchess/online.dart';
import 'package:fxnchess/pgn.dart';
import 'package:fxnchess/sfx.dart';
import 'package:fxnchess/store.dart';
import 'package:fxnchess/vfx.dart';

int perft(Position p, int d) =>
    d == 0 ? 1 : p.legal().fold(0, (n, m) => n + perft(p.apply(m), d - 1));

Future<void> openPlay(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.sports_esports_outlined));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  sfxEnabled = false;
  test('Elo and persistence', () async {
    final p = Profile('a');
    expect(p.record(1200, 1), 20);
    expect(p.record(1220, .5), 0);
    SharedPreferences.setMockInitialValues({});
    final a = Store();
    await a.load();
    a.profiles.add(p);
    a.save();
    final b = Store();
    await b.load();
    expect(b.profiles.last.elo, 1220);
  });

  test('PGN/FEN round trip', () {
    final g = parseGame('1. e4 e5 2. Nf3 {ok} Nc6 3. Bb5 (3. Bc4) a6 4. O-O *');
    expect(g.moves.length, 7);
    expect(toPgn(g, null), contains('3. Bb5 a6 4. O-O *'));
    expect(toFen(parseGame(toFen(g))), toFen(g));
  });

  const sf = '/usr/games/stockfish';
  test('Stockfish answers with legal moves', () async {
    final engine = Engine()..path = sf;
    for (final elo in [400, 1200, 2100, maxElo]) {
      final g = Game();
      final move = await engine.choose(g, elo);
      expect(g.pos.legal().map(uci), contains(uci(move)), reason: '$elo');
    }
    engine.dispose();
  }, skip: !File(sf).existsSync());

  test('move marks', () {
    final p = Game().pos;
    const m = Move(52, 36);
    expect(classify(p, m, const Eval(best: 'e2e4'), const Eval(), null), Mark.best);
    expect(classify(p, m, const Eval(best: 'd2d4'), const Eval(cp: -400), null), Mark.blunder);
  });

  test('analyse finds mate in one', () async {
    final engine = Engine()..path = sf;
    final e = await engine.analyse(Game('6k1/5ppp/8/8/8/8/8/R6K w - - 0 1'), 0);
    expect((e.best, e.cp), ('a1a8', 10000));
    engine.dispose();
  }, skip: !File(sf).existsSync());

  test('online parsers and rating estimate', () {
    const cc = '{"games":[{"rules":"chess","pgn":"1. e4 {[%clk 0:03:00]} 1... e5 1-0",'
        '"end_time":1700000000,"time_class":"blitz",'
        '"white":{"username":"a","rating":1,"result":"win"},'
        '"black":{"username":"b","rating":2,"result":"resigned"}},{"rules":"chess960"}]}';
    final games = parseChessCom(cc);
    expect(games.length, 1);
    expect(parseGame(games.first.pgn).moves.length, 2);
    const li = '{"variant":"standard","pgn":"1. d4 *","createdAt":1700000000000,"speed":"rapid",'
        '"players":{"white":{"user":{"name":"a"},"rating":1},"black":{"aiLevel":3}}}\n';
    expect(parseLichess(li).single.title, 'a (1) ½-½ Máy 3');
    expect(estimateElo(80), 1600);
  });

  test('buying charges once', () {
    final s = Store()..coins = 1500;
    expect(s.buy('b_wood', 1000), isTrue);
    expect(s.buy('b_wood', 1000), isTrue);
    expect(s.coins, 500);
    expect(s.buy('p_gold', 800), isFalse);
  });

  test('soundboard holds at most 10', () {
    final s = Store()..loadout = [];
    for (var i = 0; i < 12; i++) {
      s.toggleSound('$i');
    }
    expect(s.loadout.length, Store.maxLoadout);
  });

  testWidgets('checkmate plays the animation, then the result', (tester) async {
    await tester.pumpWidget(const FxnChess());
    await openPlay(tester);
    for (final i in [53, 45, 12, 28, 54, 38, 3, 39]) {
      await tester.tap(find.byKey(ValueKey(i)));
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.byType(MateVfx), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.text('Ván cờ kết thúc'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('Lichess puzzle format: solver moves from the end of the PGN', () {
    final p = Puzzle({
      'game': {
        'pgn': 'd4 Nf6 Nf3 g6 Nc3 Bg7 e4 d6 Be3 Nc6 d5 Nb8 Qd2 O-O O-O-O c5 Bh6 a6 a4 b5 '
            'axb5 axb5 Bxb5 Ra1+ Nb1 Nxe4 Qe3 Nxf2'
      },
      'puzzle': {'id': '8KtG9', 'rating': 1512, 'solution': ['h6g7', 'g8g7', 'e3f2'], 'themes': []},
    });
    final g = p.start();
    expect(g.pos.white, isTrue);
    for (final move in p.solution) {
      final found = g.pos.legal().where((m) => uci(m) == move);
      expect(found, isNotEmpty, reason: move);
      g.play(found.first);
    }
  });

  test('material and captured pieces', () {
    final p = Game().pos;
    expect(material(p, true), 39);
    expect(lost(p, true), '');
    expect(lost(Position.fen('4k3/8/8/8/8/8/8/4K2R w - - 0 1'), true), 'qrbbnnpppppppp');
  });

  testWidgets('queued premoves run in order', (tester) async {
    await tester.pumpWidget(const FxnChess());
    await openPlay(tester);
    for (final i in [12, 28, 28, 36, 51, 35, 48, 40]) {
      await tester.tap(find.byKey(ValueKey(i)));
      await tester.pump(const Duration(milliseconds: 300));
    }
    await tester.pumpAndSettle();
    expect(find.text('Trắng đi'), findsOneWidget);
  });

  test('perft (move generation)', () {
    const cases = [
      (startFen, 3, 8902),
      ('r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1', 2, 2039),
      ('8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1', 3, 2812),
      ('rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8', 2, 1486),
    ];
    for (final (fen, depth, nodes) in cases) {
      expect(perft(Position.fen(fen), depth), nodes, reason: fen);
    }
  });

  test('game results', () {
    final mate = Game();
    for (final m in const [Move(53, 45), Move(12, 28), Move(54, 38), Move(3, 39)]) {
      mate.play(m);
    }
    expect(mate.result, 'Đen thắng: chiếu hết');
    expect(Game('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1').result, 'Hòa: hết nước đi');
    expect(Game('8/8/4k3/8/8/3BK3/8/8 w - - 0 1').result, 'Hòa: không đủ quân chiếu hết');
    final fifty = Game('4k3/8/8/8/8/8/8/R3K3 w - - 99 80')..play(const Move(56, 48));
    expect(fifty.result, 'Hòa: luật 50 nước');
    final rep = Game();
    for (var i = 0; i < 2; i++) {
      for (final m in const [Move(62, 45), Move(6, 21), Move(45, 62), Move(21, 6)]) {
        rep.play(m);
      }
    }
    expect(rep.result, 'Hòa: lặp thế 3 lần');
  });

  testWidgets('phone and desktop layout, tap to move', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    for (final size in const [Size(360, 640), Size(1280, 720)]) {
      tester.view.physicalSize = size;
      await tester.pumpWidget(FxnChess(key: ValueKey(size)));
      await openPlay(tester);
      await tester.tap(find.byKey(const ValueKey(52)));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey(36)));
      await tester.pumpAndSettle();
      expect(find.text('Đen đi'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
