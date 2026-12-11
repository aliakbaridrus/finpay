import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_text_styles.dart';
import 'admin_dashboard_page.dart';

/// Konfigurasi kredensial gerbang Portal Admin FinPay (`/admin`).
/// Dapat ditimpa saat build/run via `--dart-define=ADMIN_EMAIL=...`
/// dan `--dart-define=ADMIN_PASSWORD=...`.
abstract final class AdminAuthConfig {
  static const String adminEmail = String.fromEnvironment(
    'ADMIN_EMAIL',
    defaultValue: 'admin@finpay.id',
  );

  static const String adminPassword = String.fromEnvironment(
    'ADMIN_PASSWORD',
    defaultValue: 'adminfinpay2026',
  );

  static bool verifyCredentials({
    required String email,
    required String password,
  }) {
    return email.trim().toLowerCase() == adminEmail.trim().toLowerCase() &&
        password == adminPassword;
  }
}

/// Gerbang autentikasi wajib sebelum membuka [AdminDashboardPage] di rute `/admin`.
class AdminLoginGate extends StatefulWidget {
  const AdminLoginGate({super.key, this.onSwitchToMobile});

  final VoidCallback? onSwitchToMobile;

  @override
  State<AdminLoginGate> createState() => _AdminLoginGateState();
}

class _AdminLoginGateState extends State<AdminLoginGate> {
  static const int _maxAttempts = 5;

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  bool _isAuthenticated = false;
  bool _obscurePassword = true;
  String? _errorText;
  int _failedAttempts = 0;
  int _lockSeconds = 0;
  Timer? _lockTimer;

  bool get _isLocked => _lockSeconds > 0;

  @override
  void dispose() {
    _lockTimer?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _startLockCountdown() {
    _lockTimer?.cancel();
    setState(() {
      _lockSeconds = 30;
      _errorText =
          'Terlalu banyak percobaan gagal. Coba lagi dalam $_lockSeconds detik.';
    });
    _lockTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_lockSeconds <= 1) {
        timer.cancel();
        setState(() {
          _lockSeconds = 0;
          _failedAttempts = 0;
          _errorText = null;
        });
      } else {
        setState(() {
          _lockSeconds--;
          _errorText =
              'Terlalu banyak percobaan gagal. Coba lagi dalam $_lockSeconds detik.';
        });
      }
    });
  }

  void _handleLogin() {
    if (_isLocked) return;

    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      setState(() {
        _errorText = 'Email dan password admin wajib diisi.';
      });
      return;
    }

    if (AdminAuthConfig.verifyCredentials(email: email, password: password)) {
      setState(() {
        _isAuthenticated = true;
        _errorText = null;
        _failedAttempts = 0;
        _passwordController.clear();
      });
      return;
    }

    final nextAttempts = _failedAttempts + 1;
    if (nextAttempts >= _maxAttempts) {
      _failedAttempts = nextAttempts;
      _startLockCountdown();
      return;
    }

    setState(() {
      _failedAttempts = nextAttempts;
      _errorText =
          'Email atau password admin salah (sisa ${_maxAttempts - nextAttempts}x percobaan).';
    });
  }

  void _handleLogout() {
    setState(() {
      _isAuthenticated = false;
      _errorText = null;
      _passwordController.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_isAuthenticated) {
      return AdminDashboardPage(
        onSwitchToMobile: widget.onSwitchToMobile,
        onLogout: _handleLogout,
      );
    }

    return Scaffold(
      backgroundColor: AppColors.navy,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: AppRadius.xlAll,
                  boxShadow: AppShadows.glow(AppColors.navy),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: AppRadius.mdAll,
                          ),
                          child: const Icon(
                            Icons.admin_panel_settings_rounded,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'FinPay Admin Portal',
                                style: AppTextStyles.h2.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'Masuk dengan akun administrator',
                                style: AppTextStyles.caption,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      enabled: !_isLocked,
                      decoration: InputDecoration(
                        labelText: 'Email Admin',
                        hintText: 'admin@finpay.id',
                        prefixIcon: const Icon(Icons.email_outlined),
                        border: OutlineInputBorder(
                          borderRadius: AppRadius.mdAll,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      enabled: !_isLocked,
                      onSubmitted: (_) => _handleLogin(),
                      decoration: InputDecoration(
                        labelText: 'Password Admin',
                        hintText: 'Masukkan password admin',
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          tooltip: _obscurePassword
                              ? 'Tampilkan password'
                              : 'Sembunyikan password',
                        ),
                        border: OutlineInputBorder(
                          borderRadius: AppRadius.mdAll,
                        ),
                      ),
                    ),
                    if (_errorText != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppColors.dangerLight,
                          borderRadius: AppRadius.smAll,
                          border: Border.all(
                            color: AppColors.danger.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              color: AppColors.danger,
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorText!,
                                style: AppTextStyles.caption.copyWith(
                                  color: AppColors.danger,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      onPressed: _isLocked ? null : _handleLogin,
                      icon: const Icon(Icons.login_rounded, size: 18),
                      label: Text(
                        _isLocked
                            ? 'Terkunci (${_lockSeconds}d)'
                            : 'Masuk Portal Admin',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.navy,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: AppRadius.mdAll,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: () {
                        if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                        } else {
                          Navigator.of(context).pushReplacementNamed('/');
                        }
                      },
                      icon: const Icon(Icons.arrow_back_rounded, size: 16),
                      label: const Text('Kembali ke Aplikasi FinPay'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
