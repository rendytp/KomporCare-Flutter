import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../models/teknisi.dart';
import '../../services/location_reporter.dart';
import '../../services/order_alert.dart';
import '../../services/teknisi_api.dart';
import '../../widgets/common.dart';
import '../../widgets/page_parts.dart';
import '../pelanggan/notifikasi_page.dart';
import 'detail_tugas_page.dart';

/// Beranda Teknisi: ketersediaan, ringkasan hari ini, kunjungan berikutnya.
class TeknisiBerandaPage extends StatefulWidget {
  const TeknisiBerandaPage({super.key, required this.refresh});

  final ValueNotifier<int> refresh;

  @override
  State<TeknisiBerandaPage> createState() => _TeknisiBerandaPageState();
}

class _TeknisiBerandaPageState extends State<TeknisiBerandaPage> {
  TechHome? _data;
  String? _error;
  bool _loading = true;
  bool _toggling = false;
  Timer? _poll;

  // Pendeteksi pesanan baru: kode pesanan yang sudah pernah terlihat.
  final Set<String> _known = {};
  bool _primed = false; // muat pertama tidak membunyikan alarm
  bool _alerting = false;

  @override
  void initState() {
    super.initState();
    widget.refresh.addListener(_load);
    _load();
    // Order baru dari sistem muncul tanpa harus menarik layar.
    _poll = Timer.periodic(const Duration(seconds: 6), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    OrderAlert.instance.stop();
    widget.refresh.removeListener(_load);
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    try {
      final d = await TeknisiApi.instance.home();
      if (!mounted) return;
      TeknisiSession.instance.available.value = d.profile.available;
      TeknisiSession.instance.hasActiveJob = d.hasActiveJob;

      // Pesanan baru = tugas berstatus "Siap berangkat" yang belum pernah terlihat.
      final all = [if (d.next != null) d.next!, ...d.others];
      final fresh = all
          .where((j) => j.status == 'accepted' && !_known.contains(j.orderCode))
          .toList();
      _known.addAll(all.map((j) => j.orderCode));
      final shouldAlert = _primed && fresh.isNotEmpty && !_alerting;
      _primed = true;

      setState(() {
        _data = d;
        _error = null;
        _loading = false;
      });

      if (shouldAlert) _showNewOrder(fresh);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (!silent && _data != null) showSnack(context, e.message, error: true);
      setState(() {
        _error = _data == null ? e.message : null;
        _loading = false;
      });
    }
  }

  /// Kotak "Pesanan baru!" dengan nada berulang sampai teknisi menjawab.
  Future<void> _showNewOrder(List<TechJob> fresh) async {
    if (!mounted) return;
    _alerting = true;
    final j = fresh.first;
    OrderAlert.instance.start();

    final go = await showDialog<bool>(
      context: context,
      useRootNavigator: true, // tampil di atas semua tab
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.notifications_active, color: AppColors.green),
            SizedBox(width: 8),
            Text('Pesanan baru!'),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(j.customerName,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(j.title, style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 8),
            Text(jadwalLabel(j.scheduledAt, j.durationMin),
                style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            const SizedBox(height: 4),
            Text(j.address, style: const TextStyle(fontSize: 12, height: 1.3)),
            if (j.distanceKm != null) ...[
              const SizedBox(height: 4),
              Text(
                  'Jarak ${j.distanceKm!.toStringAsFixed(1).replaceAll('.', ',')} km${j.etaMinutes != null ? ' • ±${j.etaMinutes} mnt' : ''}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ],
            const SizedBox(height: 6),
            Text(rupiah(j.totalPrice),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            if (fresh.length > 1) ...[
              const SizedBox(height: 8),
              Text('+ ${fresh.length - 1} pesanan baru lainnya',
                  style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
            ],
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: const Text('Nanti')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.green),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Lihat tugas'),
          ),
        ],
      ),
    );

    await OrderAlert.instance.stop();
    _alerting = false;
    if (go == true && mounted) _openJob(j);
  }

  Future<void> _toggle(bool value) async {
    setState(() => _toggling = true);
    try {
      final msg = await TeknisiApi.instance.setAvailability(value);
      if (!mounted) return;
      TeknisiSession.instance.available.value = value;
      showSnack(context, msg);
      if (value) LocationReporter.instance.tick(); // kirim posisi segera untuk pencocokan
      await _load();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _toggling = false);
    }
  }

  Future<void> _openJob(TechJob j) async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => DetailTugasPage(orderCode: j.orderCode)));
    if (mounted) _load();
  }

  Future<void> _openNotif() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const NotifikasiPage()));
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final now = DateTime.now();
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            TabHeader(
              title: 'Halo, ${d?.profile.firstName ?? 'Teknisi'}',
              subtitle: '${tanggalLengkap(now)} • Ringkasan ${jamLabel(now).replaceAll(':', '.')}',
              onBell: _openNotif,
              showDot: (d?.unread ?? 0) > 0,
            ),
            const RoleBanner('TEKNISI • Data tugas diambil dari database'),
            Expanded(child: _body(d)),
          ],
        ),
      ),
    );
  }

  Widget _body(TechHome? d) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.green));
    }
    if (_error != null || d == null) {
      return ErrorRetry(
        message: _error ?? 'Gagal memuat beranda.',
        onRetry: () {
          setState(() {
            _loading = true;
            _error = null;
          });
          _load();
        },
      );
    }

    return RefreshIndicator(
      color: AppColors.green,
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        children: [
          AvailabilityCard(
            profile: d.profile,
            busy: _toggling,
            onChanged: _toggle,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _StatTile(value: d.today, label: 'Tugas hari ini')),
              const SizedBox(width: 10),
              Expanded(child: _StatTile(value: d.waiting, label: 'Belum berangkat')),
              const SizedBox(width: 10),
              Expanded(child: _StatTile(value: d.doneToday, label: 'Selesai hari ini')),
            ],
          ),
          const SizedBox(height: 18),
          SectionTitle('Kunjungan berikutnya',
              action: d.next == null ? null : 'Detail tugas',
              onAction: d.next == null ? null : () => _openJob(d.next!)),
          const SizedBox(height: 10),
          if (d.next == null)
            EmptyNote(d.profile.available
                ? 'Belum ada tugas. Order baru akan muncul di sini otomatis.'
                : 'Aktifkan "Tersedia untuk order" agar sistem dapat memberi Anda tugas.')
          else
            _NextJobCard(job: d.next!, onOpen: () => _openJob(d.next!)),
          if (d.others.isNotEmpty) ...[
            const SizedBox(height: 18),
            const SectionTitle('Jadwal lainnya'),
            const SizedBox(height: 10),
            for (final j in d.others) ...[
              _OtherJobTile(job: j, onTap: () => _openJob(j)),
              const SizedBox(height: 8),
            ],
          ],
          const DemoFooter(
              'Order dipilih otomatis berdasarkan keahlian, jarak, dan pengalaman Anda. Posisi Anda dibagikan saat status tersedia atau sedang bertugas.'),
        ],
      ),
    );
  }
}

/// Kartu ketersediaan + sakelar (dipakai juga di halaman Akun).
class AvailabilityCard extends StatelessWidget {
  const AvailabilityCard({
    super.key,
    required this.profile,
    required this.busy,
    required this.onChanged,
  });

  final TechProfile profile;
  final bool busy;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return FormCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Tersedia untuk order',
                    style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(
                    profile.available
                        ? 'Area kerja ${profile.city} • Menerima order baru'
                        : 'Area kerja ${profile.city} • Tidak menerima order baru',
                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
              ],
            ),
          ),
          busy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.green))
              : Switch(
                  value: profile.available,
                  onChanged: onChanged,
                  thumbColor: const WidgetStatePropertyAll(Colors.white),
                  activeTrackColor: AppColors.green,
                ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.value, required this.label});
  final int value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          children: [
            Text('$value', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10, color: AppColors.textMuted)),
          ],
        ),
      );
}

class _NextJobCard extends StatelessWidget {
  const _NextJobCard({required this.job, required this.onOpen});
  final TechJob job;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final j = job;
    final routeLine = (j.distanceKm != null && j.etaMinutes != null)
        ? '${j.distanceKm!.toStringAsFixed(1).replaceAll('.', ',')} km • ±${j.etaMinutes} mnt'
        : 'Jarak belum tersedia';

    return FormCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(j.orderCode,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
              ),
              Pill(techStatusLabel(j.status, finished: j.finished)),
            ],
          ),
          const SizedBox(height: 8),
          Text(j.customerName,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          Text(j.title, style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.schedule, size: 14, color: AppColors.textMuted),
              const SizedBox(width: 6),
              Text(jadwalLabel(j.scheduledAt, j.durationMin),
                  style: const TextStyle(fontSize: 11.5)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.location_on_outlined, size: 14, color: AppColors.textMuted),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (j.addressLabel.isNotEmpty)
                      Text(j.addressLabel,
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                    Text(j.address,
                        style: const TextStyle(
                            fontSize: 11, height: 1.3, color: AppColors.textMuted)),
                  ],
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: AppColors.border),
          ),
          Row(
            children: [
              Expanded(
                child: Text(routeLine,
                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
              ),
              Text(rupiah(j.totalPrice),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 12),
          PrimaryButton(label: 'Lihat tugas & rute', icon: Icons.near_me_outlined, onPressed: onOpen),
        ],
      ),
    );
  }
}

class _OtherJobTile extends StatelessWidget {
  const _OtherJobTile({required this.job, required this.onTap});
  final TechJob job;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final end = job.durationMin == null
        ? null
        : job.scheduledAt.add(Duration(minutes: job.durationMin!));
    final time = end == null
        ? jamLabel(job.scheduledAt)
        : '${jamLabel(job.scheduledAt)}–${jamLabel(end)}';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: FormCard(
        child: Row(
          children: [
            const Icon(Icons.event_outlined, size: 18, color: AppColors.green),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$time • ${job.customerName}',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  Text('${job.orderCode} • ${job.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
                  Text(jadwalLabel(job.scheduledAt, null),
                      style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
                ],
              ),
            ),
            Pill(techStatusLabel(job.status, finished: job.finished)),
          ],
        ),
      ),
    );
  }
}
