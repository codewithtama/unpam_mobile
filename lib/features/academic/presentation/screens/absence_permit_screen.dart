import 'package:flutter/material.dart';
import 'course_projects_screen.dart';

/// Kompatibilitas navigasi: langsung membuka layar terpadu
/// Pengajuan Izin & Penugasan Proyek pada tab Absen Jalan.
class AbsencePermitScreen extends StatelessWidget {
  const AbsencePermitScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const CourseProjectsScreen(initialTabIndex: 1);
  }
}
