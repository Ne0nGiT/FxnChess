import 'package:flutter/material.dart';
import 'memes.dart';
import 'sfx.dart';
import 'skins.dart';
import 'store.dart';
import 'vfx.dart';

class ShopPage extends StatefulWidget {
  const ShopPage({super.key});
  @override
  State<ShopPage> createState() => _ShopState();
}

class _ShopState extends State<ShopPage> {
  Widget _preview(BoardTheme board, PieceSet set) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (final (i, p) in ['K', 'q', 'N', 'p'].indexed)
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            color: Color(i.isEven ? board.light : board.dark),
            child: pieceText(p, 24, set),
          ),
      ]);

  Widget _item(String id, String name, int price, bool equipped, Widget preview,
          VoidCallback equip) =>
      ListTile(
        leading: preview,
        title: Text(name),
        subtitle: Text(price == 0 || store.owned.contains(id) ? 'Đã có' : '$price xu'),
        trailing: FilledButton.tonal(
          onPressed: equipped
              ? null
              : () {
                  if (!store.buy(id, price)) return _poor();
                  setState(equip);
                  store.save();
                },
          child: Text(equipped ? 'Đang dùng' : (price == 0 || store.owned.contains(id) ? 'Dùng' : 'Mua')),
        ),
      );

  void _demo(String id) => showDialog(
        context: context,
        builder: (_) => Dialog(
          child: Container(
            width: 240,
            height: 240,
            color: Color(boardTheme.dark),
            child: MateVfx(
                id: id,
                size: 48,
                from: const Offset(24, 168),
                to: const Offset(144, 48),
                attacker: 'Q',
                king: 'k'),
          ),
        ),
      );

  void _poor() => ScaffoldMessenger.of(context)
      .showSnackBar(const SnackBar(content: Text('Không đủ xu. Thắng máy ở ván tính Elo để nhận xu.')));

  List<Widget> _pack(MemePack pack) {
    final owned = pack.price == 0 || store.owned.contains(pack.id);
    return [
      ListTile(
        title: Text(pack.name),
        subtitle: Text(owned ? 'Đã có' : '${pack.price} xu'),
        trailing: owned
            ? null
            : FilledButton.tonal(
                onPressed: () {
                  if (!store.buy(pack.id, pack.price)) return _poor();
                  setState(() {});
                  store.save();
                },
                child: const Text('Mua')),
      ),
      for (final sound in pack.sounds.entries)
        CheckboxListTile(
          title: Text(sound.value),
          secondary: IconButton(
              icon: const Icon(Icons.play_arrow), onPressed: () => playMeme(sound.key)),
          value: store.loadout.contains(sound.key),
          onChanged: owned
              ? (_) {
                  if (!store.toggleSound(sound.key)) return;
                  setState(() {});
                  store.save();
                }
              : null,
        ),
    ];
  }

  @override
  void dispose() {
    stopMeme();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      appBar: AppBar(title: const Text('Cửa hàng'), actions: [
        Padding(padding: const EdgeInsets.all(16), child: Text('🪙 ${store.coins}')),
      ]),
      body: ListView(padding: const EdgeInsets.all(8), children: [
        Text('Bộ quân', style: title),
        for (final s in pieceSets)
          _item(s.id, s.name, s.price, pieceSet.id == s.id, _preview(boardTheme, s),
              () => store.pieces = s.id),
        Text('Bàn cờ', style: title),
        for (final b in boardThemes)
          _item(b.id, b.name, b.price, boardTheme.id == b.id, _preview(b, pieceSet),
              () => store.board = b.id),
        Text('Hiệu ứng chiếu hết', style: title),
        for (final v in vfxList)
          _item(
              v.id,
              v.name,
              v.price,
              store.vfx == v.id,
              v.id == 'v_none'
                  ? const Icon(Icons.block)
                  : IconButton(icon: const Icon(Icons.play_circle), onPressed: () => _demo(v.id)),
              () => store.vfx = v.id),
        Text('Meme soundboard (${store.loadout.length}/${Store.maxLoadout})', style: title),
        for (final pack in memePacks) ..._pack(pack),
      ]),
    );
  }
}
