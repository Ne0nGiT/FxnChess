import 'package:flutter/material.dart';
import 'engine.dart';
import 'online.dart';
import 'pgn.dart';
import 'review_page.dart';
import 'store.dart';

/// Tap a game to review it; the board button pops with its PGN.
class ImportPage extends StatefulWidget {
  const ImportPage(this.engine, {super.key});
  final Engine engine;
  @override
  State<ImportPage> createState() => _ImportState();
}

class _ImportState extends State<ImportPage> {
  bool lichess = false, loading = false;
  List<RemoteGame> games = [];
  String message = '';
  late final input = TextEditingController(text: store.users['chesscom'] ?? '');
  String get _site => lichess ? 'lichess' : 'chesscom';

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final user = input.text.trim(), source = lichess, site = _site;
    if (user.isEmpty || loading) return;
    setState(() {
      loading = true;
      games = [];
      message = '';
    });
    try {
      final found = await fetchGames(source, user);
      store.users[site] = user;
      store.save();
      if (!mounted) return;
      setState(() {
        games = found;
        message = found.isEmpty ? 'Không có ván nào' : '';
      });
    } catch (e) {
      if (mounted) setState(() => message = e is String ? e : 'Lỗi kết nối hoặc dữ liệu');
    }
    if (mounted) setState(() => loading = false);
  }

  void _open(String pgn, {required bool review}) {
    try {
      final game = parseGame(pgn);
      if (review) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => ReviewPage(game, widget.engine, pgn: pgn)));
      } else {
        Navigator.pop(context, pgn);
      }
    } catch (_) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Không đọc được ván này')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Tải ván online')),
        body: SafeArea(
          child: Column(children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Chess.com')),
                ButtonSegment(value: true, label: Text('Lichess')),
              ],
              selected: {lichess},
              onSelectionChanged: loading
                  ? null
                  : (v) => setState(() {
                        lichess = v.first;
                        input.text = store.users[_site] ?? '';
                        games = [];
                        message = '';
                      }),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                controller: input,
                onSubmitted: (_) => _load(),
                decoration: InputDecoration(
                    labelText: 'Username',
                    suffixIcon: IconButton(icon: const Icon(Icons.download), onPressed: _load)),
              ),
            ),
            if (loading) const LinearProgressIndicator(),
            Text(message),
            Expanded(
              child: ListView(children: [
                for (final g in games)
                  ListTile(
                    title: Text(g.title),
                    subtitle: Text(g.date),
                    onTap: () => _open(g.pgn, review: true),
                    trailing: IconButton(
                        tooltip: 'Mở trên bàn cờ',
                        icon: const Icon(Icons.grid_on),
                        onPressed: () => _open(g.pgn, review: false)),
                  ),
              ]),
            ),
          ]),
        ),
      );
}
