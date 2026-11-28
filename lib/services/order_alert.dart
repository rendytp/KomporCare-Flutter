import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Suara + getar untuk pesanan baru. Nada berulang sampai [stop] dipanggil
/// (atau otomatis berhenti setelah 30 detik).
class OrderAlert {
  OrderAlert._();
  static final OrderAlert instance = OrderAlert._();

  final AudioPlayer _player = AudioPlayer();
  Timer? _buzz;
  Timer? _autoStop;
  bool _ringing = false;

  /// Penyebab suara gagal diputar (null bila berhasil). Ditampilkan oleh "Tes suara".
  String? lastError;

  bool get ringing => _ringing;

  /// Mengembalikan true bila suara benar-benar mulai diputar.
  /// Getar selalu dijalankan lebih dulu, sehingga tetap terasa meski suara gagal.
  Future<bool> start() async {
    if (_ringing) return true;
    _ringing = true;
    lastError = null;

    HapticFeedback.vibrate();
    _buzz = Timer.periodic(const Duration(seconds: 2), (_) => HapticFeedback.vibrate());
    _autoStop = Timer(const Duration(seconds: 30), stop);

    var ok = true;
    try {
      await _player.setReleaseMode(ReleaseMode.loop);
      await _player.setVolume(1.0);
      await _player.play(AssetSource('sounds/order_new.wav'));
      await Future<void>.delayed(const Duration(milliseconds: 700));
      if (_player.state != PlayerState.playing) {
        ok = false;
        lastError = 'Pemutar tidak mulai (status: ${_player.state.name}).';
      }
    } catch (e) {
      ok = false;
      lastError = '$e';
    }

    if (!ok) {
      debugPrint('OrderAlert: suara gagal -> $lastError');
      SystemSound.play(SystemSoundType.alert); // cadangan bila pemutar bermasalah
    }
    return ok;
  }

  Future<void> stop() async {
    _buzz?.cancel();
    _autoStop?.cancel();
    _buzz = null;
    _autoStop = null;
    if (!_ringing) return;
    _ringing = false;
    try {
      await _player.stop();
    } catch (_) {}
  }

  /// Bunyikan sebentar untuk menu "Tes suara". Mengembalikan true bila suara terputar.
  Future<bool> preview() async {
    final ok = await start();
    Timer(const Duration(milliseconds: 2200), stop);
    return ok;
  }
}
