import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

class AudioService {
  static final AudioService _instance = AudioService._internal();
  factory AudioService() => _instance;
  AudioService._internal();

  final AudioPlayer _player = AudioPlayer();
  bool soundEnabled = true;

  void setSoundEnabled(bool enabled) {
    soundEnabled = enabled;
    if (!enabled) {
      try {
        _player.stop();
      } catch (_) {}
    }
  }

  Future<void> playDoneSound() async {
    if (!soundEnabled) {
      try {
        await _player.stop();
      } catch (_) {}
      return;
    }
    try {
      await _player.stop();
      await _player.play(AssetSource('mp3/done.mp3'));
    } catch (e) {
      if (kDebugMode) {
        print('Audio playback notice: $e');
      }
    }
  }

  void toggleSound() {
    setSoundEnabled(!soundEnabled);
  }
}
