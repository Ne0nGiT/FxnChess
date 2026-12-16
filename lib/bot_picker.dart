import 'package:flutter/material.dart';
import 'bots.dart';
import 'engine.dart' show maxElo;

/// Returns the bot's Elo, 0 for two players on one device, null if dismissed.
Future<int?> pickBot(BuildContext context) => showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Chọn đối thủ', style: Theme.of(c).textTheme.titleLarge),
            const Text('Bỏ ván đang đấu máy = thua', style: TextStyle(fontSize: 12)),
            const SizedBox(height: 12),
            Flexible(
              child: GridView.count(
                shrinkWrap: true,
                crossAxisCount: 3,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: .78,
                children: [
                  _card(c, '👥', 'Hai người', 'Chung máy', 0, Colors.blueGrey, 0),
                  for (final (i, b) in bots.indexed)
                    _card(
                      c,
                      b.face,
                      b.name,
                      b.elo == maxElo ? 'Tối đa' : '~${b.elo}',
                      b.elo,
                      Color.lerp(Colors.green, Colors.red, i / (bots.length - 1))!,
                      1 + i * 5 ~/ bots.length,
                    ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );

Widget _card(BuildContext c, String face, String name, String sub, int value, Color color, int stars) =>
    InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: () => Navigator.pop(c, value),
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withAlpha(120)),
          gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [color.withAlpha(70), color.withAlpha(20)]),
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          CircleAvatar(
              radius: 26,
              backgroundColor: color.withAlpha(90),
              child: Text(face, style: const TextStyle(fontSize: 28))),
          const SizedBox(height: 6),
          Text(name, style: const TextStyle(fontWeight: FontWeight.w700), maxLines: 1),
          Text(sub, style: const TextStyle(fontSize: 12)),
          Text('★' * stars + '☆' * (5 - stars), style: TextStyle(fontSize: 11, color: color)),
        ]),
      ),
    );
