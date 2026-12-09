import 'dart:math';

import 'package:audioplayers/audioplayers.dart';

final _rand = Random();
// A few low-latency players in turn, so a beep can start before the last one ends.
final _players = () {
  // Mix with whatever's playing instead of pausing the user's music for every beep.
  AudioPlayer.global.setAudioContext(AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build()).ignore();
  return List.generate(3, (_) => AudioPlayer()..setPlayerMode(PlayerMode.lowLatency));
}();
var _next = 0;
final _since = Stopwatch()..start();

/// One beep of Duou "talking", at most one per 85 ms: a random one of the 18 synthesized notes in assets/sounds.
void babble() {
  if (_since.elapsedMilliseconds < 85) return; // speed cap: fast text skips beeps rather than buzzing
  _since.reset();
  final n = (_rand.nextInt(18) + 1).toString().padLeft(2, '0');
  _players[_next++ % _players.length].play(AssetSource('sounds/b$n.ogg'), volume: 0.35).ignore();
}
