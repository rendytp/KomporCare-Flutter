import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../models/teknisi.dart';
import '../../services/auth_service.dart';
import '../../services/location_reporter.dart';
import '../../services/order_alert.dart';
import '../../services/teknisi_api.dart';
import '../../widgets/common.dart';
import '../../widgets/page_parts.dart';
import '../pelanggan/ganti_password_page.dart';
import '../pelanggan/info_page.dart';
import '../pelanggan/notifikasi_page.dart';
import 'teknisi_beranda_page.dart' show AvailabilityCard;

/// Tab "Akun" teknisi.
class AkunTeknisiPage extends StatefulWidget {
  const AkunTeknisiPage({super.key, required this.refresh});

  final ValueNotifier<int> refresh;

  @override
  State<AkunTeknisiPage> createState() => _AkunTeknisiPageState();
}

class _AkunTeknisiPageState extends State<AkunTeknisiPage> {
  TechAccount? _data;
  String? _error;
  bool _toggling = false;

  @override
  void initState() {
    super.initState();
    widget.refresh.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    widget.refresh.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await TeknisiApi.instance.account();
      if (!mounted) return;
      TeknisiSession.instance.available.value = d.profile.available;
      setState(() {
        _data = d;
        _error = null;
      });
    } on ApiException catch (e) {
      if (mounted && _data == null) setState(() => _error = e.message);
    }
  }

  Future<void> _toggle(bool v) async {
    setState(() => _toggling = true);
    try {
      final msg = await TeknisiApi.instance.setAvailability(v);
      if (!mounted) return;
      TeknisiSession.instance.available.value = v;
      showSnack(context, msg);
      if (v) LocationReporter.instance.tick();
      await _load();
    } on ApiException catch (e) {
      if (mounted) showSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _toggling = false);
    }
  }

  Future<void> _testSound() async {
    final ok = await OrderAlert.instance.preview();
    if (!mounted) return;
    if (ok) {
      showSnack(context, 'Suara diputar. Bila tidak terdengar, naikkan volume media HP.');
    } else {
      showSnack(
        context,
        'Suara gagal diputar: ${OrderAlert.instance.lastError ?? 'tidak diketahui'}',
        error: true,
      );
    }
  }

  Future<void> _logout() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari akun?'),
        content: const Text('Anda tidak akan menerima order sampai masuk kembali.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Keluar', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    LocationReporter.instance.stop();
    await AuthService.instance.logout();
    if (mounted) {
      Navigator.of(context, rootNavigator: true)
          .pushNamedAndRemoveUntil('/login', (_) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final p = d?.profile;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            TabHeader(
              title: 'Akun teknisi',
              subtitle: 'Profil dan pengaturan ${p?.firstName ?? ''}'.trim(),
              onBell: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const NotifikasiPage())),
            ),
            const RoleBanner('TEKNISI • Profil diambil dari database'),
            Expanded(
              child: _error != null
                  ? ErrorRetry(message: _error!, onRetry: _load)
                  : d == null
                      ? const Center(child: CircularProgressIndicator(color: AppColors.green))
                      : RefreshIndicator(
                          color: AppColors.green,
                          onRefresh: _load,
                          child: ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                            children: [
                              FormCard(
                                child: Row(
                                  children: [
                                    Initials(p!.name, radius: 26),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(p.name,
                                              style: const TextStyle(
                                                  fontSize: 15, fontWeight: FontWeight.w800)),
                                          Text('Teknisi KomporCare • ${p.city}',
                                              style: const TextStyle(
                                                  fontSize: 11, color: AppColors.textMuted)),
                                          const SizedBox(height: 6),
                                          Pill(p.verified
                                              ? 'Teknisi terverifikasi'
                                              : 'Menunggu verifikasi'),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              AvailabilityCard(
                                  profile: p, busy: _toggling, onChanged: _toggle),
                              const SizedBox(height: 18),
                              const SectionTitle('Data teknis'),
                              const SizedBox(height: 10),
                              FormCard(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _Field('Nomor telepon', p.phone),
                                    _Field('Email', p.email),
                                    _Field('Layanan & area kerja',
                                        '${d.services.isEmpty ? '-' : d.services.join(', ')}\n${p.city}${(p.areas ?? '').isNotEmpty ? ' • ${p.areas}' : ''}'),
                                    _Field('Pengalaman & rating',
                                        '${p.experienceYear} tahun • ${p.totalJobs > 0 ? p.ratingAvg.toStringAsFixed(1) : 'Belum ada rating'} • ${p.totalJobs} pekerjaan',
                                        last: true),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 18),
                              const SectionTitle('Pengaturan & bantuan'),
                              const SizedBox(height: 10),
                              Container(
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Column(
                                  children: [
                                    _Menu(
                                      icon: Icons.notifications_none,
                                      title: 'Notifikasi penugasan',
                                      subtitle: 'Order baru dan pembaruan tugas',
                                      onTap: () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                              builder: (_) => const NotifikasiPage())),
                                    ),
                                    const Divider(height: 1, color: AppColors.border),
                                    _Menu(
                                      icon: Icons.volume_up_outlined,
                                      title: 'Tes suara pesanan baru',
                                      subtitle: 'Pastikan volume media HP tidak nol',
                                      onTap: _testSound,
                                    ),
                                    const Divider(height: 1, color: AppColors.border),
                                    _Menu(
                                      icon: Icons.lock_outline,
                                      title: 'Keamanan akun',
                                      subtitle: 'Ganti kata sandi',
                                      onTap: () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                              builder: (_) => const GantiPasswordPage())),
                                    ),
                                    const Divider(height: 1, color: AppColors.border),
                                    _Menu(
                                      icon: Icons.headset_mic_outlined,
                                      title: 'Bantuan teknisi',
                                      subtitle: 'Hubungi pengelola KomporCare',
                                      onTap: () => Navigator.of(context).push(
                                          MaterialPageRoute(
                                              builder: (_) => InfoPage.technicianHelp())),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 18),
                              SizedBox(
                                width: double.infinity,
                                height: 46,
                                child: OutlinedButton.icon(
                                  onPressed: _logout,
                                  icon: const Icon(Icons.logout, size: 16),
                                  label: const Text('Keluar dari akun'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.error,
                                    backgroundColor: AppColors.surface,
                                    side: const BorderSide(color: AppColors.border),
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                              ),
                              const DemoFooter('KomporCare v1.0.0 • Akun teknisi'),
                            ],
                          ),
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value, {this.last = false});
  final String label;
  final String value;
  final bool last;

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: last ? 0 : 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
            const SizedBox(height: 2),
            Text(value, style: const TextStyle(fontSize: 12.5, height: 1.35)),
          ],
        ),
      );
}

class _Menu extends StatelessWidget {
  const _Menu({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              Icon(icon, size: 18, color: AppColors.green),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                    Text(subtitle,
                        style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, size: 18, color: AppColors.textMuted),
            ],
          ),
        ),
      );
}
