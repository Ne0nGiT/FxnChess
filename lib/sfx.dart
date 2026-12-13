import 'package:audioplayers/audioplayers.dart';

bool sfxEnabled = true;
final _players = <String, AudioPlayer>{};

Future<void> playSfx(String name) async {
  if (!sfxEnabled) return;
  try {
    final p = _players[name] ??= AudioPlayer();
    await p.stop();
    await p.play(AssetSource('sfx/$name.wav'));
  } catch (_) {
    // Sound must never break the game.
  }
}
