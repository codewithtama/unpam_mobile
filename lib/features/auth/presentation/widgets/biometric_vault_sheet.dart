import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:unpam_mobile/core/widgets/responsive_layout.dart';
import 'package:unpam_mobile/features/auth/presentation/providers/biometric_provider.dart';
import 'package:unpam_mobile/theme/app_theme.dart';

import 'package:unpam_mobile/core/widgets/the_pams_toast.dart';
class BiometricVaultSheet extends StatefulWidget {
  const BiometricVaultSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.appColors.surface,
      builder: (_) => const BiometricVaultSheet(),
    );
  }

  @override
  State<BiometricVaultSheet> createState() => _BiometricVaultSheetState();
}

class _BiometricVaultSheetState extends State<BiometricVaultSheet> {
  final TextEditingController _nimController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isEditing = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nimController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleSave() async {
    final nim = _nimController.text.trim();
    final pass = _passwordController.text.trim();

    if (nim.isEmpty || pass.isEmpty) {
      setState(() {
        _errorMessage = 'NIM dan Password tidak boleh kosong.';
      });
      return;
    }

    setState(() {
      _errorMessage = null;
    });

    final bioProv = context.read<BiometricProvider>();
    final success = await bioProv.saveCredentials(nim: nim, password: pass);

    if (!mounted) return;

    if (success) {
      setState(() {
        _isEditing = false;
      });
      ThePamsToast.success(context, 'Akun Anda berhasil disimpan dan dikunci dengan sidik jari!');
      Navigator.pop(context);
    } else {
      setState(() {
        _errorMessage =
            'Pemeriksaan sidik jari dibatalkan atau tidak cocok. Data akun tidak disimpan.';
      });
    }
  }

  Future<void> _handleDelete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('Hapus Akun Tersimpan?'),
        content: const Text(
          'Data login yang tersimpan di HP ini akan dihapus secara permanen.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.dangerRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      await context.read<BiometricProvider>().clearCredentials();
      if (mounted) {
        ThePamsToast.success(context, 'Data akun tersimpan berhasil dihapus.');
        Navigator.pop(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final bioProv = context.watch<BiometricProvider>();
    final hasCreds = bioProv.hasSavedCredentials && !_isEditing;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return AdaptiveContentFrame(
      maxWidth: 640,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: colors.border),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 16),
                      decoration: BoxDecoration(
                        color: colors.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors.accentMuted,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.fingerprint_rounded,
                          color: colors.accent,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Masuk Cepat dengan Sidik Jari',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Masuk ke Mentari & My UNPAM cukup pakai sidik jari',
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
                  const SizedBox(height: 16),
                  Divider(height: 1, color: colors.border),
                  const SizedBox(height: 16),
                  if (hasCreds) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.surfaceAlt,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: colors.border),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: colors.successMuted,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.verified_user_rounded,
                                  color: AppTheme.successGreen,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Akun Tersimpan & Aman',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: colors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'NIM: ${bioProv.savedNim ?? "-"}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: colors.accent,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          Divider(height: 1, color: colors.border),
                          const SizedBox(height: 10),
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            title: Text(
                              'Deteksi Otomatis Halaman Login',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: colors.textPrimary,
                              ),
                            ),
                            subtitle: Text(
                              'Tampilkan prompt sidik jari instan saat form login Mentari terbuka.',
                              style: TextStyle(
                                fontSize: 11,
                                color: colors.textMuted,
                              ),
                            ),
                            value: bioProv.isAutoLoginEnabled,
                            activeThumbColor: colors.accent,
                            onChanged: (val) =>
                                bioProv.setAutoLoginEnabled(val),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: colors.textPrimary,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              side: BorderSide(color: colors.border),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: () {
                              setState(() {
                                _isEditing = true;
                                _nimController.text = bioProv.savedNim ?? '';
                                _passwordController.clear();
                              });
                            },
                            icon: const Icon(Icons.edit_rounded, size: 16),
                            label: const Text(
                              'Ubah Akun',
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              foregroundColor: AppTheme.dangerRed,
                              side: BorderSide(
                                color: Color.lerp(
                                  colors.surface,
                                  AppTheme.dangerRed,
                                  0.5,
                                )!,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: bioProv.isLoading ? null : _handleDelete,
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 16,
                            ),
                            label: const Text(
                              'Hapus Akun',
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.accentMuted,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: Color.lerp(
                            colors.accentMuted,
                            colors.accent,
                            0.2,
                          )!,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.shield_outlined,
                            size: 18,
                            color: colors.accent,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'NIM dan kata sandi Anda disimpan dengan aman di HP ini dan dikunci sidik jari.',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: colors.accent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _nimController,
                      keyboardType: TextInputType.number,
                      style: TextStyle(color: colors.textPrimary),
                      decoration: const InputDecoration(
                        labelText: 'Nomor Induk Mahasiswa (NIM)',
                        hintText: 'Contoh: 201011400000',
                        prefixIcon: Icon(Icons.badge_outlined, size: 20),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      style: TextStyle(color: colors.textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Password Akun Mentari',
                        prefixIcon: const Icon(
                          Icons.lock_outline_rounded,
                          size: 20,
                        ),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off_rounded
                                : Icons.visibility_rounded,
                            size: 20,
                          ),
                          onPressed: () {
                            setState(
                              () => _obscurePassword = !_obscurePassword,
                            );
                          },
                        ),
                      ),
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _errorMessage!,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.dangerRed,
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        if (_isEditing) ...[
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                                foregroundColor: colors.textPrimary,
                                side: BorderSide(color: colors.border),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              onPressed: () =>
                                  setState(() => _isEditing = false),
                              child: const Text('Batal'),
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          flex: 2,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: colors.accent,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            onPressed: bioProv.isLoading ? null : _handleSave,
                            icon: const Icon(
                              Icons.fingerprint_rounded,
                              size: 20,
                            ),
                            label: Text(
                              bioProv.isLoading
                                  ? 'Menyimpan...'
                                  : 'Simpan & Kunci Sidik Jari',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
