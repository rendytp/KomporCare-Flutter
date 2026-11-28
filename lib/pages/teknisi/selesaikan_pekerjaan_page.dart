import 'package:flutter/material.dart';

import '../../core/api_client.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../models/teknisi.dart';
import '../../services/teknisi_api.dart';
import '../../widgets/common.dart';
import '../../widgets/page_parts.dart';

/// "Selesaikan pekerjaan": diagnosis, tindakan, pemeriksaan akhir, suku cadang,
/// dan biaya akhir. Mengembalikan `true` bila berhasil disimpan.
class SelesaikanPekerjaanPage extends StatefulWidget {
  const SelesaikanPekerjaanPage({super.key, required this.job});

  final TechJob job;

  @override
  State<SelesaikanPekerjaanPage> createState() => _SelesaikanPekerjaanPageState();
}

class _SelesaikanPekerjaanPageState extends State<SelesaikanPekerjaanPage> {
  final _diagnosis = TextEditingController();
  final _action = TextEditingController();
  late final Map<String, bool> _checks = {for (final c in widget.job.checks) c: false};
  final List<TechPart> _parts = [];
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _diagnosis.dispose();
    _action.dispose();
    super.dispose();
  }

  double get _partsTotal => _parts.fold(0, (s, p) => s + p.amount);
  double get _total => widget.job.subtotal + widget.job.transportFee + _partsTotal;
  bool get _allChecked => _checks.values.every((v) => v);

  Future<void> _addPart() async {
    final part = await showDialog<TechPart>(
      context: context,
      builder: (_) => const _AddPartDialog(),
    );
    if (part != null && mounted) setState(() => _parts.add(part));
  }

  Future<void> _save() async {
    if (_diagnosis.text.trim().length < 5 || _action.text.trim().length < 5) {
      setState(() => _error = 'Isi diagnosis dan tindakan servis.');
      return;
    }
    if (!_allChecked) {
      setState(() => _error = 'Semua pemeriksaan akhir harus dicentang, terutama pengecekan kebocoran gas.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await TeknisiApi.instance.finish(
        widget.job.orderCode,
        diagnosis: _diagnosis.text,
        action: _action.text,
        checks: _checks.entries.where((e) => e.value).map((e) => e.key).toList(),
        parts: _parts,
      );
      if (!mounted) return;
      showSnack(context, 'Laporan tersimpan. Pelanggan dapat membayar.');
      Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final j = widget.job;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SubHeader(
                title: 'Selesaikan pekerjaan',
                subtitle: '${j.orderCode} • ${j.customerName}'),
            const RoleBanner('TEKNISI • Laporan pekerjaan dan biaya akhir'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                children: [
                  const FieldLabel('Diagnosis'),
                  TextField(
                    controller: _diagnosis,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 1000,
                    style: const TextStyle(fontSize: 13),
                    decoration: const InputDecoration(
                        hintText: 'Contoh: nozel tungku kanan tersumbat, kotoran pada saluran',
                        counterText: ''),
                  ),
                  const SizedBox(height: 12),
                  const FieldLabel('Tindakan servis'),
                  TextField(
                    controller: _action,
                    minLines: 2,
                    maxLines: 4,
                    maxLength: 1000,
                    style: const TextStyle(fontSize: 13),
                    decoration: const InputDecoration(
                        hintText: 'Contoh: membersihkan nozel & saluran, ganti nozel, uji api',
                        counterText: ''),
                  ),
                  const SizedBox(height: 16),
                  const Text('Pemeriksaan akhir',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  FormCard(
                    child: Column(
                      children: [
                        for (final e in _checks.entries)
                          CheckboxListTile(
                            value: e.value,
                            onChanged: (v) => setState(() => _checks[e.key] = v ?? false),
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            activeColor: AppColors.green,
                            title: Text(e.key, style: const TextStyle(fontSize: 12)),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => showSnack(context, 'Unggah foto hasil servis akan segera hadir.'),
                    icon: const Icon(Icons.add_a_photo_outlined, size: 16),
                    label: const Text('Tambahkan foto hasil servis (opsional)',
                        style: TextStyle(fontSize: 11.5)),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(double.infinity, 44),
                      backgroundColor: AppColors.surface,
                      foregroundColor: AppColors.text,
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text('Biaya akhir',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  FormCard(
                    child: Column(
                      children: [
                        for (final i in j.items)
                          _Line('${i.name}${i.qty > 1 ? ' ×${i.qty}' : ''}', rupiah(i.price * i.qty)),
                        if (j.transportFee > 0) _Line('Biaya kunjungan', rupiah(j.transportFee)),
                        for (var i = 0; i < _parts.length; i++)
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                    '${_parts[i].name}${_parts[i].qty > 1 ? ' ×${_parts[i].qty}' : ''}',
                                    style: const TextStyle(
                                        fontSize: 12, color: AppColors.textMuted)),
                              ),
                              Text(rupiah(_parts[i].amount),
                                  style: const TextStyle(
                                      fontSize: 12, fontWeight: FontWeight.w600)),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                onPressed: () => setState(() => _parts.removeAt(i)),
                                icon: const Icon(Icons.close, size: 16, color: AppColors.error),
                              ),
                            ],
                          ),
                        TextButton.icon(
                          onPressed: _addPart,
                          icon: const Icon(Icons.add, size: 16),
                          label: const Text('Tambah suku cadang',
                              style: TextStyle(fontSize: 12)),
                        ),
                        const Divider(height: 1, color: AppColors.border),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            const Expanded(
                                child: Text('Total pembayaran',
                                    style: TextStyle(
                                        fontSize: 12.5, fontWeight: FontWeight.w700))),
                            Text(rupiah(_total),
                                style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.green)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const InfoBox(
                    child: Text(
                        'Setelah disimpan, pelanggan memilih Tunai atau QRIS. Biaya suku cadang hanya ditagihkan bila tercantum di sini.'),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(_error!,
                        style: const TextStyle(fontSize: 12, color: AppColors.error)),
                  ],
                  const SizedBox(height: 14),
                  PrimaryButton(
                    label: 'Simpan & lanjut ke pembayaran',
                    icon: Icons.check,
                    loading: _saving,
                    onPressed: _save,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.k, this.v);
  final String k;
  final String v;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
                child: Text(k,
                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted))),
            Text(v, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

/// Dialog tambah suku cadang. Kontroler dikelola State dialog ini sendiri, jadi
/// baru dibuang setelah dialog benar-benar hilang (aman dari error saat animasi tutup).
class _AddPartDialog extends StatefulWidget {
  const _AddPartDialog();

  @override
  State<_AddPartDialog> createState() => _AddPartDialogState();
}

class _AddPartDialogState extends State<_AddPartDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _qty = TextEditingController(text: '1');
  final _price = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _qty.dispose();
    _price.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(
      TechPart(
        name: _name.text.trim(),
        qty: int.parse(_qty.text.trim()),
        price: double.parse(_price.text.trim()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tambah suku cadang'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Nama (mis. Nozel pengganti)'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Wajib diisi' : null,
              ),
              TextFormField(
                controller: _qty,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Jumlah'),
                validator: (v) {
                  final n = int.tryParse((v ?? '').trim());
                  return (n == null || n < 1 || n > 20) ? '1 sampai 20' : null;
                },
              ),
              TextFormField(
                controller: _price,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Harga satuan (Rp)'),
                onFieldSubmitted: (_) => _submit(),
                validator: (v) {
                  final n = double.tryParse((v ?? '').trim());
                  return (n == null || n < 0 || n > 5000000) ? 'Harga tidak valid' : null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Batal')),
        TextButton(onPressed: _submit, child: const Text('Tambah')),
      ],
    );
  }
}
