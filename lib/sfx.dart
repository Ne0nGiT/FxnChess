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

AudioPlayer? _meme;

/// Without this, on Android a move sound would cut off a playing meme.
Future<void> initAudio() async {
  try {
    await AudioPlayer.global.setAudioContext(
        AudioContext(android: const AudioContextAndroid(audioFocus: AndroidAudioFocus.none)));
  } catch (_) {}
}

/// One meme at a time; a new one replaces the current one.
Future<void> playMeme(String id) async {
  if (!sfxEnabled) return;
  try {
    final p = _meme ??= AudioPlayer();
    await p.stop();
    await p.play(AssetSource('memes/$id.mp3'));
  } catch (_) {}
}

Future<void> stopMeme() async {
  try {
    await _meme?.stop();
  } catch (_) {}
}
