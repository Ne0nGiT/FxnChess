import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'engine.dart';
import 'import_page.dart';
import 'main.dart' show GamePage;
import 'online_page.dart';
import 'profile_page.dart';
import 'puzzle_page.dart';
import 'shop_page.dart';
import 'store.dart';

/// Tabs ask the board screen to do something through these.
final openGame = ValueNotifier<String?>(null); // PGN to show on the board
final newGameRequest = ValueNotifier<bool>(false);

class Shell extends StatefulWidget {
  const Shell({required this.onTheme, super.key});
  final void Function(bool isDark) onTheme;
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int tab = 0;
  final visited = {0};

  @override
  void initState() {
    super.initState();
    openGame.addListener(_jump);
    newGameRequest.addListener(_jump);
  }

  @override
  void dispose() {
    openGame.removeListener(_jump);
    newGameRequest.removeListener(_jump);
    super.dispose();
  }

  void _jump() {
    if (openGame.value != null || newGameRequest.value) _go(1);
  }

  void _go(int i) => setState(() {
        tab = i;
        visited.add(i);
      });

  @override
  Widget build(BuildContext context) {
    const none = SizedBox.shrink();
    return WebGate(
      child: Scaffold(
        // Sảnh, Cửa hàng and Hồ sơ rebuild on every visit so coins and stats stay fresh.
        body: IndexedStack(index: tab, children: [
          tab == 0 ? HomeTab(onGo: _go) : none,
          visited.contains(1) ? GamePage(onTheme: widget.onTheme) : none,
          visited.contains(2) ? const PuzzlePage() : none,
          tab == 3 ? const ShopPage() : none,
          tab == 4 ? ProfilePage(onPick: (pgn) => openGame.value = pgn) : none,
        ]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: tab,
          onDestinationSelected: _go,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Sảnh'),
            NavigationDestination(
                icon: Icon(Icons.sports_esports_outlined),
                selectedIcon: Icon(Icons.sports_esports),
                label: 'Chơi'),
            NavigationDestination(icon: Icon(Icons.extension_outlined), selectedIcon: Icon(Icons.extension), label: 'Câu đố'),
            NavigationDestination(icon: Icon(Icons.storefront_outlined), selectedIcon: Icon(Icons.storefront), label: 'Cửa hàng'),
            NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Hồ sơ'),
          ],
        ),
      ),
    );
  }
}

class HomeTab extends StatelessWidget {
  const HomeTab({required this.onGo, super.key});
  final void Function(int tab) onGo;

  Widget _tile(IconData icon, String title, String sub, Color color, VoidCallback onTap) => Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [color, Color.lerp(color, Colors.black, .4)!]),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, color: Colors.white, size: 30),
                const Spacer(),
                Text(title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                Text(sub,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final p = store.profile, text = Theme.of(context).textTheme;
    void open(Widget page) => Navigator.push(context, MaterialPageRoute(builder: (_) => page));
    return Scaffold(
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Row(children: [
            CircleAvatar(radius: 26, child: Text(p.name[0].toUpperCase(), style: text.titleLarge)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Xin chào, ${p.name}', style: text.titleLarge),
                Text('Elo ${p.elo} · ${p.win} thắng ${p.draw} hòa ${p.loss} thua'),
              ]),
            ),
            Chip(label: Text('🪙 ${store.coins}')),
          ]),
          const SizedBox(height: 16),
          if (store.current != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.play_circle),
                title: const Text('Ván đang chơi dở'),
                subtitle: const Text('Chạm để chơi tiếp'),
                onTap: () => onGo(1),
              ),
            ),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.0,
            children: [
              _tile(Icons.smart_toy, 'Đấu máy', '12 bot, từ Mầm Non đến Stockfish', Colors.teal,
                  () => newGameRequest.value = true),
              _tile(Icons.public, 'Chơi online', 'Ghép trận hoặc mã phòng', Colors.indigo,
                  () => open(const OnlinePage())),
              _tile(Icons.extension, 'Câu đố', 'Elo ${store.puzzleRating} · đã giải ${store.puzzleSolved}',
                  Colors.deepOrange, () => onGo(2)),
              _tile(Icons.travel_explore, 'Ván từ Chess.com / Lichess', 'Tải về và phân tích',
                  Colors.purple, () => open(ImportPage(sharedEngine))),
            ],
          ),
        ]),
      ),
    );
  }
}

/// On the web, Android visitors can pick the APK or keep playing in the browser.
class WebGate extends StatefulWidget {
  const WebGate({required this.child, super.key});
  final Widget child;
  @override
  State<WebGate> createState() => _WebGateState();
}

class _WebGateState extends State<WebGate> {
  bool entered = false;

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb || entered || defaultTargetPlatform != TargetPlatform.android) return widget.child;
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('♞', style: TextStyle(fontSize: 72)),
            Text('FxnChess', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            const Text('Cài app Android để chơi mượt hơn với Stockfish mạnh nhất.',
                textAlign: TextAlign.center),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () => launchUrl(Uri.base.resolve('fxnchess.apk')),
              icon: const Icon(Icons.download),
              label: const Text('Tải APK cho Android'),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
                onPressed: () => setState(() => entered = true),
                child: const Text('Chơi ngay trên web')),
          ]),
        ),
      ),
    );
  }
}
