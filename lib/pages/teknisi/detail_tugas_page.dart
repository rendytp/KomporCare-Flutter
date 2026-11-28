import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../models/teknisi.dart';
import '../../services/location_reporter.dart';
import '../../services/teknisi_api.dart';
import '../../widgets/common.dart';
import '../../widgets/page_parts.dart';
import '../pelanggan/chat_page.dart';
import 'selesaikan_pekerjaan_page.dart';

/// Detail tugas: pelanggan, rute, estimasi, dan aksi sesuai tahap
/// (Mulai perjalanan -> Saya sudah tiba -> Selesaikan pekerjaan -> Terima tunai).
class DetailTugasPage extends StatefulWidget {
  const DetailTugasPage({super.key, required this.orderCode});

  final String orderCode;

  @override
  State<DetailTugasPage> createState() => _DetailTugasPageState();
}

class _DetailTugasPageState extends State<DetailTugasPage> {
  TechJob? _job;
  String? _error;
  bool _busy = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 8), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final j = await TeknisiApi.instance.job(widget.orderCode);
      if (!mounted) return;
      setState(() {
        _job = j;
        _error = null;
      });
      if (j.status == 'completed' || j.status == 'cancelled') _poll?.cancel();
    } on ApiException catch (e) {
      if (mounted && _job == null) setState(() => _error = e.message);
      if (mounted && !silent && _job != null) showSnack(context, e.message, error: true);
    }
  }

  /// Menjalankan aksi lalu memuat ulang.
  Future<void> _run(Future<String?> Function() action) async {
    setState(() => _busy = true);
    try {
      final msg = await action();
      if (!mounted) return;
      if (msg != null && msg.isNotEmpty) showSnack(context, msg);
      LocationReporter.instance.tick();
      await _load();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _depart() => _run(() async {
        await TeknisiApi.instance.depart(widget.orderCode);
        return 'Perjalanan dimulai. Pelanggan dapat melacak posisi Anda.';
      });

  Future<void> _arrive() => _run(() async {
        await TeknisiApi.instance.arrive(widget.orderCode);
        return 'Servis dimulai.';
      });

  Future<void> _finish() async {
    final j = _job;
    if (j == null) return;
    final done = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => SelesaikanPekerjaanPage(job: j)),
    );
    if (done == true && mounted) _load();
  }

  Future<void> _confirmCash() async {
    final j = _job!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Terima pembayaran tunai?'),
        content: Text('Pastikan uang ${rupiah(j.totalPrice)} sudah Anda terima dari pelanggan.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Belum')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sudah diterima')),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() => TeknisiApi.instance.confirmCash(widget.orderCode));
  }

  Future<void> _chat() async {
    setState(() => _busy = true);
    try {
      final id = await TeknisiApi.instance.openJobChat(widget.orderCode);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ChatPage(conversationId: id, asTechnician: true),
      ));
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openMaps() async {
    final j = _job;
    if (j == null || !j.hasDestination) {
      showSnack(context, 'Alamat ini belum punya pin lokasi.', error: true);
      return;
    }
    final uri = Uri.parse(
        'https://www.google.com/maps/dir/?api=1&destination=${j.destLat},${j.destLng}&travelmode=motorcycle');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) {
      Clipboard.setData(ClipboardData(text: '${j.destLat},${j.destLng}'));
      showSnack(context, 'Peta tidak dapat dibuka. Koordinat disalin.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final j = _job;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SubHeader(
              title: 'Detail tugas',
              subtitle: j == null
                  ? widget.orderCode
                  : '${j.orderCode} • ${tanggalLengkap(j.scheduledAt)}',
            ),
            const RoleBanner('TEKNISI • Detail tugas dan rute'),
            Expanded(child: _body(j)),
            if (j != null) _ActionBar(job: j, busy: _busy, onDepart: _depart, onArrive: _arrive,
                onFinish: _finish, onCash: _confirmCash),
          ],
        ),
      ),
    );
  }

  Widget _body(TechJob? j) {
    if (j == null) {
      return _error != null
          ? ErrorRetry(message: _error!, onRetry: _load)
          : const Center(child: CircularProgressIndicator(color: AppColors.green));
    }

    final eta = j.etaMinutes;

    // Tile kedua mengikuti status pesanan di database, bukan jam perangkat:
    // jadwal (accepted), perkiraan tiba (on_the_way), atau status pekerjaan.
    late final String timeLabel;
    late final String timeValue;
    switch (j.status) {
      case 'accepted':
        timeLabel = 'Jadwal kunjungan';
        timeValue = jamLabel(j.scheduledAt).replaceAll(':', '.');
      case 'on_the_way':
        timeLabel = 'Perkiraan tiba';
        timeValue = eta == null
            ? '-'
            : '${jamLabel(DateTime.now().add(Duration(minutes: eta))).replaceAll(':', '.')} WIB';
      default:
        timeLabel = 'Status';
        timeValue = techStatusLabel(j.status, finished: j.finished);
    }

    return RefreshIndicator(
      color: AppColors.green,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        children: [
          Row(
            children: [
              Pill(techStatusLabel(j.status, finished: j.finished)),
              const SizedBox(width: 8),
              Text(jadwalLabel(j.scheduledAt, j.durationMin),
                  style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
            ],
          ),
          const SizedBox(height: 12),
          FormCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Initials(j.customerName, radius: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(j.customerName,
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w800)),
                          Text('Pelanggan${j.customerPhone != null ? ' • ${j.customerPhone}' : ''}',
                              style: const TextStyle(
                                  fontSize: 11, color: AppColors.textMuted)),
                        ],
                      ),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(height: 1, color: AppColors.border),
                ),
                Text(j.title,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                if ((j.complaintNote ?? '').isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('Keluhan: ${j.complaintNote}',
                      style: const TextStyle(fontSize: 11.5, height: 1.35)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          const SectionTitle('Rute kunjungan', trailing: 'Perkiraan'),
          const SizedBox(height: 10),
          if (j.hasDestination) _RouteMap(job: j) else const EmptyNote('Alamat pelanggan belum punya pin lokasi.'),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _InfoTile(
                  label: 'Estimasi perjalanan',
                  value: (j.distanceKm != null && eta != null)
                      ? '${j.distanceKm!.toStringAsFixed(1).replaceAll('.', ',')} km • $eta mnt'
                      : '-',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(child: _InfoTile(label: timeLabel, value: timeValue)),
            ],
          ),
          const SizedBox(height: 10),
          FormCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.location_on_outlined, size: 16, color: AppColors.textMuted),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (j.addressLabel.isNotEmpty)
                            Text(j.addressLabel,
                                style: const TextStyle(
                                    fontSize: 12.5, fontWeight: FontWeight.w700)),
                          Text(j.address,
                              style: const TextStyle(fontSize: 11.5, height: 1.35)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: SmallButton(
                          label: 'Chat ${j.customerFirstName}',
                          icon: Icons.chat_bubble_outline,
                          filled: false,
                          onPressed: _busy ? null : _chat),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SmallButton(
                          label: 'Lihat rute',
                          icon: Icons.near_me_outlined,
                          filled: false,
                          onPressed: _openMaps),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          FormCard(
            child: Column(
              children: [
                Row(
                  children: [
                    const Expanded(
                        child: Text('Estimasi layanan + kunjungan',
                            style: TextStyle(fontSize: 12, color: AppColors.textMuted))),
                    Text(rupiah(j.totalPrice),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  ],
                ),
                if (j.parts.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  for (final p in j.parts)
                    Row(
                      children: [
                        Expanded(
                            child: Text('${p.name} ×${p.qty}',
                                style: const TextStyle(
                                    fontSize: 11, color: AppColors.textMuted))),
                        Text(rupiah(p.amount), style: const TextStyle(fontSize: 11)),
                      ],
                    ),
                ],
              ],
            ),
          ),
          if (j.status == 'in_progress' && j.finished && !j.isPaid) ...[
            const SizedBox(height: 10),
            const InfoBox(
              title: 'Menunggu pembayaran pelanggan',
              child: Text(
                  'Pelanggan memilih Tunai atau QRIS. Untuk tunai, tekan "Terima tunai" setelah uang Anda terima. QRIS terkonfirmasi otomatis.'),
            ),
          ],
          const SizedBox(height: 10),
          const InfoBox(
            child: Text(
                'Rute dan waktu tiba bersifat perkiraan. Posisi Anda dibagikan ke pelanggan selama perjalanan.'),
          ),
        ],
      ),
    );
  }
}

class _RouteMap extends StatelessWidget {
  const _RouteMap({required this.job});
  final TechJob job;

  @override
  Widget build(BuildContext context) {
    final home = LatLng(job.destLat!, job.destLng!);
    final tech = job.hasTechLocation ? LatLng(job.techLat!, job.techLng!) : null;

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: 180,
        child: Stack(
          children: [
            FlutterMap(
              key: ValueKey('${tech?.latitude},${tech?.longitude}'),
              options: MapOptions(
                initialCenter: home,
                initialZoom: 15,
                initialCameraFit: tech == null
                    ? null
                    : CameraFit.bounds(
                        bounds: LatLngBounds.fromPoints([home, tech]),
                        padding: const EdgeInsets.all(40),
                        maxZoom: 17,
                      ),
                interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.example.komporcare',
                ),
                if (tech != null)
                  PolylineLayer(polylines: [
                    Polyline(points: [tech, home], strokeWidth: 4, color: AppColors.green),
                  ]),
                MarkerLayer(markers: [
                  Marker(
                    point: home,
                    width: 40,
                    height: 40,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.green,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(Icons.home, size: 20, color: Colors.white),
                    ),
                  ),
                  if (tech != null)
                    Marker(
                      point: tech,
                      width: 40,
                      height: 40,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.green, width: 2),
                        ),
                        child: const Icon(Icons.two_wheeler, size: 20, color: AppColors.green),
                      ),
                    ),
                ]),
              ],
            ),
            if (tech == null)
              Positioned(
                left: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                      color: Colors.white, borderRadius: BorderRadius.circular(8)),
                  child: const Text('Posisi Anda belum terkirim (aktifkan lokasi)',
                      style: TextStyle(fontSize: 10.5)),
                ),
              ),
            const Positioned(
              right: 6,
              bottom: 4,
              child: Text('© OpenStreetMap contributors',
                  style: TextStyle(fontSize: 8.5, color: Colors.black54)),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.greenSoft,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
            const SizedBox(height: 4),
            Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          ],
        ),
      );
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.job,
    required this.busy,
    required this.onDepart,
    required this.onArrive,
    required this.onFinish,
    required this.onCash,
  });

  final TechJob job;
  final bool busy;
  final VoidCallback onDepart;
  final VoidCallback onArrive;
  final VoidCallback onFinish;
  final VoidCallback onCash;

  @override
  Widget build(BuildContext context) {
    Widget? button;
    switch (job.status) {
      case 'accepted':
        button = PrimaryButton(
            label: 'Mulai perjalanan', icon: Icons.two_wheeler, loading: busy, onPressed: onDepart);
      case 'on_the_way':
        button = PrimaryButton(
            label: 'Saya sudah tiba', icon: Icons.place_outlined, loading: busy, onPressed: onArrive);
      case 'in_progress':
        button = job.finished
            ? PrimaryButton(
                label: 'Terima tunai ${rupiah(job.totalPrice)}',
                icon: Icons.payments_outlined,
                loading: busy,
                onPressed: onCash)
            : PrimaryButton(
                label: 'Selesaikan pekerjaan',
                icon: Icons.task_alt,
                loading: busy,
                onPressed: onFinish);
    }
    if (button == null) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: button,
    );
  }
}
