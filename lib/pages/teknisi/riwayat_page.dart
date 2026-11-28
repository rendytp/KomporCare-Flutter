import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../models/teknisi.dart';
import '../../services/auth_service.dart';
import '../../services/teknisi_api.dart';
import '../../widgets/common.dart';
import '../../widgets/page_parts.dart';
import '../pelanggan/notifikasi_page.dart';

/// Riwayat pekerjaan selesai dengan filter tanggal dan ringkasan.
class RiwayatPage extends StatefulWidget {
  const RiwayatPage({super.key, required this.refresh});

  final ValueNotifier<int> refresh;

  @override
  State<RiwayatPage> createState() => _RiwayatPageState();
}

class _RiwayatPageState extends State<RiwayatPage> {
  late DateTimeRange _range;
  TechHistory? _data;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _range = DateTimeRange(
      start: DateTime(now.year, now.month, now.day).subtract(const Duration(days: 6)),
      end: DateTime(now.year, now.month, now.day),
    );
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
      final d = await TeknisiApi.instance.history(from: _range.start, to: _range.end);
      if (!mounted) return;
      setState(() {
        _data = d;
        _error = null;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _data == null ? e.message : null;
        _loading = false;
      });
      if (_data != null) showSnack(context, e.message, error: true);
    }
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 1),
      lastDate: now,
      initialDateRange: _range,
    );
    if (r == null) return;
    setState(() {
      _range = r;
      _loading = true;
    });
    _load();
  }

  String _short(DateTime d) => '${d.day} ${_mon[d.month - 1]} ${d.year}';
  static const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

  @override
  Widget build(BuildContext context) {
    final name = AuthService.instance.currentUser?.fullName.split(' ').first ?? 'Anda';
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            TabHeader(
              title: 'Riwayat pekerjaan',
              subtitle: 'Pekerjaan yang sudah $name selesaikan',
              onBell: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const NotifikasiPage())),
            ),
            const RoleBanner('TEKNISI • Riwayat diambil dari database'),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.green));
    }
    final d = _data;
    if (_error != null || d == null) {
      return ErrorRetry(
        message: _error ?? 'Gagal memuat riwayat.',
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
          InkWell(
            onTap: _pickRange,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const Icon(Icons.calendar_today_outlined, size: 16, color: AppColors.green),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text('${_short(_range.start)} – ${_short(_range.end)}',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                  ),
                  const Icon(Icons.expand_more, size: 18, color: AppColors.textMuted),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.greenSoft,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.greenBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${d.count}',
                          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
                      const Text('Pekerjaan selesai',
                          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(rupiah(d.total),
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      const Text('Total nilai pekerjaan',
                          style: TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          SectionTitle('Pekerjaan selesai', trailing: '${d.count} pekerjaan'),
          const SizedBox(height: 10),
          if (d.jobs.isEmpty)
            const EmptyNote('Belum ada pekerjaan selesai pada rentang tanggal ini.')
          else
            for (final j in d.jobs) ...[
              _HistoryCard(job: j),
              const SizedBox(height: 10),
            ],
          const DemoFooter(
              'Nilai pekerjaan adalah total tagihan pelanggan, sebelum komisi platform.'),
        ],
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.job});
  final TechJob job;

  @override
  Widget build(BuildContext context) {
    final done = job.completedAt ?? job.scheduledAt;
    final pay = [
      if ((job.paymentMethod ?? '').isNotEmpty) job.paymentMethod!,
      if (job.isPaid) 'Lunas',
    ].join(' • ');

    return FormCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(job.orderCode,
                    style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
              ),
              const Pill('Selesai'),
            ],
          ),
          const SizedBox(height: 6),
          Text(job.customerName,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
          Text(job.title, style: const TextStyle(fontSize: 11.5)),
          const SizedBox(height: 2),
          Text(job.address,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
          const SizedBox(height: 2),
          Text('${tanggalLengkap(done)} • ${jamLabel(done)}',
              style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted)),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Divider(height: 1, color: AppColors.border),
          ),
          Row(
            children: [
              Expanded(
                child: Text(pay,
                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
              ),
              Text(rupiah(job.totalPrice),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            ],
          ),
        ],
      ),
    );
  }
}
