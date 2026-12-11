import 'dart:math';

import 'package:audioplayers/audioplayers.dart';

final _rand = Random();

// One low-latency player per note, each loaded once. Sharing a few players across the 18 notes swapped their source
// on every beep, and a low-latency player that has just been given a new source plays nothing until it has loaded.
final _players = () {
  // Mix with whatever's playing instead of pausing the user's music for every beep.
  AudioPlayer.global.setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build()).ignore();
  return [for (var n = 1; n <= 18; n++) _load('sounds/b${n.toString().padLeft(2, '0')}.ogg')];
}();

AudioPlayer _load(String asset) {
  final p = AudioPlayer();
  () async {
    await p.setPlayerMode(PlayerMode.lowLatency);
    await p.setReleaseMode(ReleaseMode.stop); // keeps the note loaded after it plays
    await p.setVolume(0.35);
    await p.setSource(AssetSource(asset));
  }().ignore();
  return p;
}

final _since = Stopwatch()..start();

/// Loads the notes ahead of the first beep. Call when a chat opens.
void warmUpSounds() => _players;

/// One beep of Duou "talking", at most one per 85 ms: a random one of the 18 synthesized notes in assets/sounds.
void babble() {
  if (_since.elapsedMilliseconds < 85) return; // speed cap: fast text skips beeps rather than buzzing
  _since.reset();
  final p = _players[_rand.nextInt(_players.length)];
  p.stop().then((_) => p.resume()).ignore();
}
