import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'chess.dart';
import 'clock.dart';
import 'engine.dart' show uci;
import 'memes.dart';
import 'sfx.dart';
import 'skins.dart';
import 'store.dart';
import 'vfx.dart';

class OnlinePage extends StatefulWidget {
  const OnlinePage({super.key});
  @override
  State<OnlinePage> createState() => _OnlineState();
}

class _OnlineState extends State<OnlinePage> {
  late final url = TextEditingController(text: store.users['server'] ?? 'fxnchess.onrender.com');
  final room = TextEditingController();
  final controls = timeControls.where((t) => t.$2 > 0).toList();
  late var control = controls[2];
  WebSocket? socket;
  Timer? ticker;
  Game game = Game();
  List<int> left = [0, 0];
  final since = Stopwatch();
  bool? white; // null until a match starts
  bool over = false, connecting = false, closed = false, muted = false;
  String? mateVfx; // winner's checkmate animation
  String status = '', opponent = '';
  int? selected;
  bool get playing => white != null && !over;

  @override
  void initState() {
    super.initState();
    ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (playing) setState(() {});
    });
  }

  @override
  void dispose() {
    closed = true;
    ticker?.cancel();
    socket?.close();
    url.dispose();
    room.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    var address = url.text.trim();
    if (connecting || closed || address.isEmpty) return;
    if (!address.contains('://')) address = 'wss://$address';
    address = address.replaceFirst(RegExp('^http'), 'ws');
    setState(() {
      connecting = true;
      status = 'Đang kết nối (server ngủ có thể mất khoảng 1 phút)…';
    });
    try {
      final s = await WebSocket.connect(address).timeout(const Duration(seconds: 90));
      if (closed) {
        s.close();
        return;
      }
      s.pingInterval = const Duration(seconds: 10);
      socket = s;
      store.users['server'] = url.text.trim();
      store.save();
      s.listen(_receive, onDone: _lost, onError: (_) {});
      _send({'t': 'hello', 'name': store.profile.name, 'token': store.users['token'], 'vfx': store.vfx});
    } catch (_) {
      status = 'Không kết nối được';
      if (playing) Future.delayed(const Duration(seconds: 3), _connect);
    }
    if (mounted) setState(() => connecting = false);
  }

  void _lost() {
    if (closed || !mounted) return;
    setState(() {
      socket = null;
      status = 'Mất kết nối, đang thử lại…';
    });
    Future.delayed(const Duration(seconds: 3), _connect);
  }

  void _send(Map<String, Object?> message) => socket?.add(jsonEncode(message));

  void _receive(dynamic data) {
    if (!mounted) return;
    final m = jsonDecode(data as String) as Map<String, dynamic>;
    setState(() {
      switch (m['t']) {
        case 'welcome':
          store.users['token'] = m['token'];
          store.save();
          status = 'Elo online: ${m['elo']}';
          if (playing && m['playing'] != true) {
            over = true;
            status = 'Ván trước đã kết thúc trên server';
          }
        case 'wait':
          status = m['code'] == null ? 'Đang tìm đối thủ…' : 'Mã phòng: ${m['code']}';
        case 'start':
          white = m['white'];
          opponent = '${m['name']} (${m['elo']})${m['rated'] ? '' : ' · không tính Elo'}';
          game = Game();
          left = [m['base'] * 1000, m['base'] * 1000];
          over = false;
          mateVfx = null;
          selected = null;
          status = '';
        case 'state':
          final next = Game();
          for (final name in m['moves']) {
            next.play(next.pos.legal().firstWhere((x) => uci(x) == name));
          }
          if (next.moves.length > game.moves.length) playSfx(next.pos.inCheck ? 'check' : 'move');
          game = next;
          left = List<int>.from(m['left']);
          since
            ..reset()
            ..start();
          selected = null;
        case 'over':
          over = true;
          since.stop();
          playSfx('end');
          final d = m['delta'] as int;
          status = '${m['result']}\nElo ${m['elo']} (${d >= 0 ? '+' : ''}$d)';
          store.users['token'] = m['token'];
          store.save();
          final id = m['vfx'] as String?;
          if ((m['result'] as String).endsWith(': chiếu hết') && id != null) {
            mateVfx = vfxList.any((v) => v.id == id) ? id : 'v_launch';
          }
        case 'sound':
          final meme = '${m['id']}';
          if (!muted && memePacks.any((p) => p.sounds.containsKey(meme))) playMeme(meme);
        case 'error':
          status = m['message'];
      }
    });
  }

  Future<void> _tap(int i) async {
    if (!playing || game.pos.white != white) return;
    final from = selected;
    final options =
        from == null ? <Move>[] : game.pos.legal(from).where((m) => m.to == i).toList();
    if (options.isEmpty) {
      setState(() => selected = game.pos.legal(i).isEmpty ? null : i);
      return;
    }
    Move? move = options.first;
    if (options.length > 1) {
      move = await showDialog<Move>(
        context: context,
        builder: (c) => SimpleDialog(title: const Text('Phong cấp'), children: [
          for (final o in options)
            SimpleDialogOption(
                onPressed: () => Navigator.pop(c, o),
                child: Text('${glyph[o.promo]}\uFE0E',
                    style: const TextStyle(fontSize: 32, fontFamily: 'Pieces'))),
        ]),
      );
    }
    if (move == null) return;
    _send({'t': 'move', 'm': uci(move)});
    if (mounted) setState(() => selected = null);
  }

  Widget _board() => AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(builder: (context, box) {
          final s = box.maxWidth / 8, pos = game.pos;
          final targets = selected == null ? <int>{} : {for (final m in pos.legal(selected)) m.to};
          final last = game.moves.isEmpty ? null : game.moves.last;
          final king = pos.board.indexOf(pos.white ? 'K' : 'k');
          final checkers = mateVfx != null && mateVfx != 'v_none' ? pos.checkers() : const <int>[];
          final attacker = checkers.contains(last?.to) ? last!.to : checkers.firstOrNull;
          Offset at(int i) {
            final v = white == false ? 63 - i : i;
            return Offset(v % 8 * s, v ~/ 8 * s);
          }

          return Stack(clipBehavior: Clip.none, children: [
            GridView.count(
              crossAxisCount: 8,
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (var v = 0; v < 64; v++)
                  Builder(builder: (_) {
                    final i = white == false ? 63 - v : v, p = pos.board[i];
                    var color =
                        Color((i ~/ 8 + i % 8).isEven ? boardTheme.light : boardTheme.dark);
                    if (i == last?.from || i == last?.to) {
                      color = Color.alphaBlend(const Color(0x66E8C547), color);
                    }
                    if (i == selected || targets.contains(i)) {
                      color = Color.alphaBlend(const Color(0x8833A06F), color);
                    }
                    final hidden = attacker != null && (i == attacker || i == king);
                    return GestureDetector(
                      onTap: () => _tap(i),
                      child: ColoredBox(
                        color: color,
                        child: p == '' || hidden ? null : Center(child: pieceText(p, s * .76)),
                      ),
                    );
                  }),
              ],
            ),
            if (attacker != null)
              Positioned.fill(
                child: IgnorePointer(
                  child: MateVfx(
                    id: mateVfx!,
                    size: s,
                    from: at(attacker),
                    to: at(king),
                    attacker: pos.board[attacker],
                    king: pos.board[king],
                  ),
                ),
              ),
          ]);
        }),
      );

  Widget _clock(bool side) {
    final running = playing && game.moves.isNotEmpty && game.pos.white == side;
    var ms = left[side ? 0 : 1] - (running ? since.elapsedMilliseconds : 0);
    if (ms < 0) ms = 0;
    return Text('${side == white ? store.profile.name : opponent}  ${clockText(Duration(milliseconds: ms))}',
        style: Theme.of(context).textTheme.titleMedium);
  }

  Widget _lobby() => Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            DropdownButton(
              value: control,
              items: [for (final t in controls) DropdownMenuItem(value: t, child: Text(t.$1))],
              onChanged: (t) => setState(() => control = t!),
            ),
            FilledButton(
                onPressed: () => _send({'t': 'queue', 'base': control.$2 * 60, 'inc': control.$3}),
                child: const Text('Tìm trận')),
            OutlinedButton(
                onPressed: () => _send({'t': 'create', 'base': control.$2 * 60, 'inc': control.$3}),
                child: const Text('Tạo phòng')),
            SizedBox(
              width: 180,
              child: TextField(
                controller: room,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                    labelText: 'Mã phòng',
                    suffixIcon: IconButton(
                        icon: const Icon(Icons.login),
                        onPressed: () => _send({'t': 'join', 'code': room.text}))),
              ),
            ),
          ]);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Chơi online'), actions: [
          IconButton(
              tooltip: 'Tắt/bật meme của đối thủ',
              icon: Icon(muted ? Icons.volume_off : Icons.volume_up),
              onPressed: () => setState(() => muted = !muted)),
        ]),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(children: [
              if (socket == null && !playing) ...[
                TextField(
                    controller: url,
                    decoration: const InputDecoration(labelText: 'Địa chỉ server')),
                const SizedBox(height: 8),
                FilledButton(
                    onPressed: connecting ? null : _connect, child: const Text('Kết nối')),
              ],
              SelectableText(status, textAlign: TextAlign.center),
              if (white != null) ...[
                _clock(!white!),
                Expanded(child: Center(child: _board())),
                _clock(white!),
                if (playing)
                  SoundPanel(
                    ids: store.loadout.take(5).toList(), // online matches allow 5 slots
                    onPlay: (id) {
                      playMeme(id);
                      _send({'t': 'sound', 'id': id});
                    },
                  ),
              ] else
                const Spacer(),
              if (playing)
                TextButton(
                    onPressed: () => _send({'t': 'resign'}), child: const Text('Đầu hàng'))
              else if (socket != null)
                _lobby(),
            ]),
          ),
        ),
      );
}
