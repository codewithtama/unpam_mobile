import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../../theme/app_theme.dart';

/// Preferensi untuk menyembunyikan pop-up tutorial login otomatis.
const String hideLoginTutorialPrefKey = 'thepams_hide_login_tutorial_v1';

/// Menampilkan dialog tutorial 3 langkah login (Satu UNPAM -> My UNPAM -> Mentari).
Future<void> showLoginTutorialDialog(
  BuildContext context, {
  SharedPreferences? prefs,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => LoginTutorialDialog(prefs: prefs),
  );
}

/// Dialog panduan agar pengguna memahami alur wajib:
/// 1) Login Satu UNPAM, 2) Klik/buka My UNPAM, 3) Klik/buka Mentari.
class LoginTutorialDialog extends StatefulWidget {
  final SharedPreferences? prefs;

  const LoginTutorialDialog({super.key, this.prefs});

  @override
  State<LoginTutorialDialog> createState() => _LoginTutorialDialogState();
}

class _LoginTutorialDialogState extends State<LoginTutorialDialog> {
  bool _dontShowAgain = false;

  Future<void> _confirmAndClose() async {
    if (_dontShowAgain) {
      final prefs = widget.prefs ?? await SharedPreferences.getInstance();
      await prefs.setBool(hideLoginTutorialPrefKey, true);
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Dialog(
      backgroundColor: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: colors.border),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 560),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: context.appColors.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.route_rounded,
                      color: context.appColors.accent,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Panduan Sinkronisasi Login',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Ikuti 3 langkah agar semua data dapat diambil',
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              const Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _TutorialStepCard(
                        stepNumber: '1',
                        icon: Icons.login_rounded,
                        title: 'Login Satu UNPAM',
                        description:
                            'Masukkan NIM & password Anda, lalu selesaikan verifikasi OTP Telegram jika diminta.',
                      ),
                      SizedBox(height: 10),
                      _TutorialStepCard(
                        stepNumber: '2',
                        icon: Icons.school_rounded,
                        title: 'Klik / Buka My UNPAM',
                        description:
                            'Setelah masuk dashboard Satu UNPAM, tunggu perpindahan otomatis atau klik kartu My UNPAM (dan konfirmasi domain) agar data Jadwal, Nilai, KRS, & Keuangan tersinkron.',
                      ),
                      SizedBox(height: 10),
                      _TutorialStepCard(
                        stepNumber: '3',
                        icon: Icons.menu_book_rounded,
                        title: 'Klik / Buka Mentari',
                        description:
                            'Pastikan juga klik kartu Mentari hingga ketiga indikator di atas bercentang hijau agar Mata Kuliah, Modul, Forum, Kuis, & Tugas dapat diambil.',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() => _dontShowAgain = !_dontShowAgain),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: Checkbox(
                          value: _dontShowAgain,
                          onChanged: (val) =>
                              setState(() => _dontShowAgain = val ?? false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Jangan tampilkan otomatis lagi',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: colors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _confirmAndClose,
                  icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                  label: const Text('Mengerti, Mulai Login'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TutorialStepCard extends StatelessWidget {
  final String stepNumber;
  final IconData icon;
  final String title;
  final String description;

  const _TutorialStepCard({
    required this.stepNumber,
    required this.icon,
    required this.title,
    required this.description,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: context.appColors.accent,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              stepNumber,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 15, color: context.appColors.accent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.35,
                    color: colors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
