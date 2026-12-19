import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../widgets/dashboard_nav_content.dart';

/// Breakpoint lebar layar untuk menentukan mode layout. Di atas ini
/// (tablet landscape, desktop web) pakai sidebar permanen; di bawahnya
/// (HP, tablet portrait sempit) pakai drawer yang bisa ditutup - supaya
/// konten utama tetap lega, tidak "dimakan" sidebar yang kepanjangan
/// dipaksakan muat di layar sempit.
const double _wideBreakpoint = 900;

class DashboardShell extends StatelessWidget {
  const DashboardShell({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final currentPath = GoRouterState.of(context).matchedLocation;
    final isWide = MediaQuery.of(context).size.width >= _wideBreakpoint;

    if (isWide) {
      return Scaffold(
        body: Row(
          children: [
            SizedBox(
              width: 260,
              child: Material(
                elevation: 1,
                child: DashboardNavContent(currentPath: currentPath),
              ),
            ),
            Expanded(
              child: Container(
                color: Colors.grey.shade50,
                child: SafeArea(child: child),
              ),
            ),
          ],
        ),
      );
    }

    // Layout sempit: drawer + AppBar dengan hamburger (default Scaffold
    // sudah otomatis menampilkan tombol hamburger kalau properti `drawer`
    // diisi, tidak perlu kode tambahan untuk itu).
    return Scaffold(
      appBar: AppBar(title: const Text('Owner')),
      drawer: Drawer(
        width: 280,
        child: DashboardNavContent(
          currentPath: currentPath,
          onNavigate: () => Navigator.of(context).pop(), // tutup drawer setelah pilih menu
        ),
      ),
      backgroundColor: Colors.grey.shade50,
      body: child,
    );
  }
}
