import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import 'teknisi_api.dart';

/// Status sesi teknisi yang dibaca pelapor lokasi.
class TeknisiSession {
  TeknisiSession._();
  static final TeknisiSession instance = TeknisiSession._();

  final ValueNotifier<bool> available = ValueNotifier<bool>(false);
  bool hasActiveJob = false;

  /// Lokasi hanya dibagikan saat teknisi tersedia atau sedang punya tugas aktif.
  bool get shouldReport => available.value || hasActiveJob;
}

/// Mengirim posisi teknisi ke server tiap 20 detik. Dipakai untuk pencocokan
/// teknisi terdekat dan pelacakan oleh pelanggan.
class LocationReporter {
  LocationReporter._();
  static final LocationReporter instance = LocationReporter._();

  Timer? _timer;
  bool _busy = false;
  bool _denied = false;

  void start() {
    _timer ??= Timer.periodic(const Duration(seconds: 20), (_) => tick());
    tick();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> tick() async {
    if (_busy || _denied || !TeknisiSession.instance.shouldReport) return;
    _busy = true;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        _denied = true; // jangan terus-menerus meminta izin
        return;
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      ).timeout(const Duration(seconds: 15));
      await TeknisiApi.instance.updateLocation(pos.latitude, pos.longitude);
    } catch (_) {
      // gagal sesaat diabaikan; dicoba lagi pada siklus berikutnya
    } finally {
      _busy = false;
    }
  }
}
