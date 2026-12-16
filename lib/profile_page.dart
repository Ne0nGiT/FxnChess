import 'dart:math';
import 'package:flutter/material.dart';
import 'sfx.dart';
import 'store.dart';

/// Pops with the PGN of a saved game when one is tapped.
class ProfilePage extends StatefulWidget {
  const ProfilePage({this.onPick, super.key});
  final void Function(String pgn)? onPick; // set when shown as a tab
  @override
  State<ProfilePage> createState() => _ProfileState();
}

class _ProfileState extends State<ProfilePage> {
  void _update(VoidCallback change) {
    setState(change);
    store.save();
  }

  Future<void> _add() async {
    var name = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hồ sơ mới'),
        content: TextField(autofocus: true, maxLength: 20, onChanged: (v) => name = v),
        actions: [TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Tạo'))],
      ),
    );
    if (ok != true || name.trim().isEmpty || !mounted) return;
    _update(() {
      store.profiles.add(Profile(name.trim()));
      store.active = store.profiles.length - 1;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = store.profile, theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Hồ sơ & thống kê')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Wrap(spacing: 8, children: [
          for (var i = 0; i < store.profiles.length; i++)
            ChoiceChip(
                label: Text(store.profiles[i].name),
                selected: i == store.active,
                onSelected: (_) => _update(() => store.active = i)),
          ActionChip(label: const Text('+ Thêm'), onPressed: _add),
        ]),
        const SizedBox(height: 16),
        Text('Elo ${p.elo}', style: theme.textTheme.displaySmall),
        Text('Thắng ${p.win} · Hòa ${p.draw} · Thua ${p.loss}'),
        const SizedBox(height: 12),
        SizedBox(height: 100, child: CustomPaint(painter: _Chart(p.history, theme.colorScheme.primary))),
        SwitchListTile(
          title: const Text('Âm thanh'),
          value: store.sound,
          onChanged: (v) => _update(() => sfxEnabled = store.sound = v),
        ),
        Text('Ván đã lưu', style: theme.textTheme.titleMedium),
        for (final g in store.games)
          ListTile(
            // Red = not counted for Elo. Old bot games have no flag.
            title: Text(g['title'],
                style: (g['rated'] ?? (g['title'] as String).startsWith('Máy'))
                    ? null
                    : const TextStyle(color: Colors.red)),
            subtitle: Text(g['date']),
            onTap: () => widget.onPick != null
                ? widget.onPick!(g['pgn'] as String)
                : Navigator.pop(context, g['pgn'] as String),
          ),
      ]),
    );
  }
}

class _Chart extends CustomPainter {
  _Chart(this.values, this.color);
  final List<int> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final low = values.reduce(min), span = max(1, values.reduce(max) - low);
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height * (1 - (values[i] - low) / span);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
  }

  @override
  bool shouldRepaint(_Chart old) => true;
}
