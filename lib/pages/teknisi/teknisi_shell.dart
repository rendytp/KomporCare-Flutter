import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';
import '../../services/location_reporter.dart';
import 'akun_teknisi_page.dart';
import 'riwayat_page.dart';
import 'teknisi_beranda_page.dart';

/// Kerangka aplikasi Teknisi: Beranda, Riwayat, Akun. Tiap tab punya Navigator
/// sendiri supaya bottom navigation tetap tampil di halaman turunan.
class TeknisiShell extends StatefulWidget {
  const TeknisiShell({super.key});

  @override
  State<TeknisiShell> createState() => _TeknisiShellState();
}

class _TeknisiShellState extends State<TeknisiShell> {
  int _index = 0;
  final _navKeys = List.generate(3, (_) => GlobalKey<NavigatorState>());
  final _refresh = List.generate(3, (_) => ValueNotifier<int>(0));

  @override
  void initState() {
    super.initState();
    LocationReporter.instance.start();
  }

  @override
  void dispose() {
    LocationReporter.instance.stop();
    for (final r in _refresh) {
      r.dispose();
    }
    super.dispose();
  }

  void _select(int i) {
    if (i == _index) {
      _navKeys[i].currentState?.popUntil((r) => r.isFirst);
      return;
    }
    setState(() => _index = i);
    _refresh[i].value++;
  }

  void _onBack(bool didPop, Object? result) {
    if (didPop) return;
    final nav = _navKeys[_index].currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
    } else if (_index != 0) {
      setState(() => _index = 0);
    } else {
      SystemNavigator.pop();
    }
  }

  Widget _tab(int i, WidgetBuilder root) => Navigator(
        key: _navKeys[i],
        onGenerateRoute: (_) => MaterialPageRoute(builder: root),
      );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: _onBack,
      child: Scaffold(
        body: IndexedStack(
          index: _index,
          children: [
            _tab(0, (_) => TeknisiBerandaPage(refresh: _refresh[0])),
            _tab(1, (_) => RiwayatPage(refresh: _refresh[1])),
            _tab(2, (_) => AkunTeknisiPage(refresh: _refresh[2])),
          ],
        ),
        bottomNavigationBar: DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: BottomNavigationBar(
            currentIndex: _index,
            onTap: _select,
            type: BottomNavigationBarType.fixed,
            backgroundColor: AppColors.surface,
            elevation: 0,
            selectedItemColor: AppColors.green,
            unselectedItemColor: AppColors.textMuted,
            selectedFontSize: 11,
            unselectedFontSize: 11,
            selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700),
            items: const [
              BottomNavigationBarItem(icon: Icon(Icons.grid_view_outlined), label: 'Beranda'),
              BottomNavigationBarItem(icon: Icon(Icons.fact_check_outlined), label: 'Riwayat'),
              BottomNavigationBarItem(icon: Icon(Icons.person_outline), label: 'Akun'),
            ],
          ),
        ),
      ),
    );
  }
}
