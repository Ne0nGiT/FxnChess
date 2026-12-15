import 'package:flutter/material.dart';
import 'sfx.dart';
import 'store.dart';

typedef MemePack = ({String id, String name, int price, Map<String, String> sounds});

/// Sound id = file name in assets/memes/.
const memePacks = <MemePack>[
  (
    id: 'm_levy',
    name: 'GothamChess / Evil Levy',
    price: 0,
    sounds: {
      'sac_rook': 'Sacrifice the Rook',
      'sac_queen_org': 'Sac the Queen?',
      'sac_queen_new': 'Sac the Queen (new)',
    }
  ),
  (
    id: 'm_alien',
    name: 'Witty Alien',
    price: 1000,
    sounds: {'alien_gambit': 'Alien Gambit', 'beat_magnus': 'Beat Magnus'}
  ),
];

String memeName(String id) =>
    memePacks.map((p) => p.sounds[id]).whereType<String>().firstOrNull ?? id;

/// Collapsible in-game panel with the equipped sounds.
class SoundPanel extends StatefulWidget {
  const SoundPanel({this.ids, this.onPlay, super.key});
  final List<String>? ids; // defaults to the equipped sounds
  final void Function(String)? onPlay;
  @override
  State<SoundPanel> createState() => _SoundPanelState();
}

class _SoundPanelState extends State<SoundPanel> {
  bool open = false;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        TextButton.icon(
          onPressed: () => setState(() => open = !open),
          icon: Icon(open ? Icons.expand_more : Icons.expand_less),
          label: const Text('Soundboard'),
        ),
        if (open)
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 130),
            child: SingleChildScrollView(
              child: Wrap(spacing: 6, runSpacing: 4, alignment: WrapAlignment.center, children: [
                for (final id in widget.ids ?? store.loadout)
                  ActionChip(
                      label: Text(memeName(id)),
                      onPressed: () => (widget.onPlay ?? playMeme)(id)),
                if ((widget.ids ?? store.loadout).isEmpty)
                  const Text('Chưa trang bị âm thanh, vào Cửa hàng để chọn')
                else
                  const ActionChip(
                      avatar: Icon(Icons.stop), label: Text('Dừng'), onPressed: stopMeme),
              ]),
            ),
          ),
      ]);
}
