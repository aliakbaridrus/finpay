import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../data/services/auth_service.dart';
import '../../../data/services/fonnte_otp_service.dart';
import '../../main/main_page.dart';
import '../auth_config.dart';
import '../data/auth_flow_args.dart';
import '../data/auth_repository.dart';
import '../widgets/auth_hero_scaffold.dart';
import '../widgets/auth_routes.dart';
import '../widgets/pin_pad.dart';
import '../widgets/shake.dart';
import 'create_pin_page.dart';
import 'reset_password_page.dart';

/// Langkah 2: verifikasi kode OTP 4 digit yang dikirim melalui WhatsApp (Fonnte API).
/// Memiliki hitung mundur kirim ulang dan pembatasan 3 kali percobaan salah.
class OtpPage extends StatefulWidget {
  const OtpPage({super.key, required this.args});

  final AuthFlowArgs args;

  @override
  State<OtpPage> createState() => _OtpPageState();
}

class _OtpPageState extends State<OtpPage> {
  static const int _length = 4;
  static const int _resendSeconds = 30;
  static const int _maxWrong = 3;

  String _code = '';
  String? _error;
  String? _deliveryNotice;
  bool _sentViaFonnte = false;
  bool _sending = false;
  int _wrong = 0;
  int _shake = 0;
  int _seconds = _resendSeconds;
  Timer? _timer;

  bool get _blocked => _wrong >= _maxWrong;
  bool get _isLogin => widget.args.purpose == AuthPurpose.login;
  bool get _isResetPin => widget.args.purpose == AuthPurpose.resetPin;
  bool get _isResetPassword => widget.args.purpose == AuthPurpose.resetPassword;
  bool get _isReset => _isResetPin || _isResetPassword;

  String get _purposeLabel => switch (widget.args.purpose) {
        AuthPurpose.login => 'Masuk Akun FinPay',
        AuthPurpose.register => 'Pendaftaran Akun Baru',
        AuthPurpose.resetPassword => 'Reset Password',
        AuthPurpose.resetPin => 'Reset PIN',
      };

  @override
  void initState() {
    super.initState();
    _dispatchWhatsAppOtp();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _dispatchWhatsAppOtp() async {
    setState(() {
      _sending = true;
      _deliveryNotice = null;
    });
    _startTimer();

    final result = await FonnteOtpService.instance.sendOtp(
      phone: widget.args.phone,
      purposeLabel: _purposeLabel,
    );
    if (!mounted) return;

    setState(() {
      _sending = false;
      _sentViaFonnte = result.sentViaFonnte;
      _deliveryNotice = result.sentViaFonnte
          ? 'Kode OTP 4 digit berhasil dikirim ke WhatsApp $_maskedPhone.'
          : result.errorMessage;
    });
  }

  void _startTimer() {
    _timer?.cancel();
    _seconds = _resendSeconds;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _seconds--);
      if (_seconds <= 0) timer.cancel();
    });
  }

  /// "81234567890" -> "+62 812-••••-90"
  String get _maskedPhone {
    final digits = widget.args.phone;
    if (digits.length < 6) return '+62 $digits';
    return '+62 ${digits.substring(0, 3)}-••••-${digits.substring(digits.length - 2)}';
  }

  String get _countdown {
    final s = _seconds.toString().padLeft(2, '0');
    return '00:$s';
  }

  void _onDigit(String digit) {
    if (_code.length >= _length || _blocked || _sending) return;
    setState(() {
      _code += digit;
      _error = null;
    });
    if (_code.length == _length) {
      Future.delayed(const Duration(milliseconds: 200), () {
        if (mounted) _verify();
      });
    }
  }

  void _onBackspace() {
    if (_code.isEmpty) return;
    setState(() => _code = _code.substring(0, _code.length - 1));
  }

  Future<void> _verify() async {
    final check = FonnteOtpService.instance.verifyOtp(
      phone: widget.args.phone,
      inputCode: _code,
    );

    if (!check.valid) {
      HapticFeedback.heavyImpact();
      final wrong = _wrong + 1;
      setState(() {
        _wrong = wrong;
        _code = '';
        _shake++;
        _error = check.error ??
            (wrong >= _maxWrong
                ? 'Terlalu banyak percobaan. Minta kode baru.'
                : 'Kode OTP salah. Sisa percobaan: ${_maxWrong - wrong}x.');
      });
      return;
    }

    // Login: aktifkan sesi dan masuk ke Beranda.
    if (_isLogin) {
      AuthService.instance.isLoggedInNotifier.value = true;
      Navigator.of(context).pushAndRemoveUntil(
        authRoute<void>(const MainPage()),
        (route) => false,
      );
      return;
    }

    // Pemulihan akun: setelah OTP terbukti benar, cek apakah nomor terdaftar.
    if (_isReset) {
      final exists = authRepository.phoneExists(widget.args.phone) ||
          await AuthService.instance.hasAccountWithPhone(widget.args.phone);
      if (!mounted) return;
      if (!exists) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Nomor ini belum terdaftar. Silakan daftar dulu.'),
          ),
        );
        Navigator.of(context).popUntil((route) => route.isFirst);
        return;
      }
    }

    if (!mounted) return;
    if (_isResetPassword) {
      Navigator.of(context).push(
        authRoute<void>(ResetPasswordPage(args: widget.args)),
      );
      return;
    }

    Navigator.of(context).push(authRoute<void>(CreatePinPage(args: widget.args)));
  }

  Future<void> _resend() async {
    setState(() {
      _code = '';
      _error = null;
      _wrong = 0;
    });
    await _dispatchWhatsAppOtp();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _sentViaFonnte
              ? 'Kode OTP baru berhasil dikirim ke WhatsApp $_maskedPhone'
              : 'Mengirim ulang kode OTP WhatsApp...',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final canResend = (_seconds <= 0 || _blocked) && !_sending;

    return AuthHeroScaffold(
      title: 'Verifikasi WhatsApp',
      subtitle:
          'Masukkan 4 digit kode OTP yang dikirim ke WhatsApp $_maskedPhone untuk $_purposeLabel.',
      children: [
        // Badge status pengiriman WhatsApp (Fonnte)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm + 2,
          ),
          decoration: BoxDecoration(
            color: _sending
                ? AppColors.primaryLight
                : (_sentViaFonnte
                    ? AppColors.successLight
                    : AppColors.goldLight),
            borderRadius: AppRadius.mdAll,
            border: Border.all(
              color: (_sending
                      ? AppColors.primary
                      : (_sentViaFonnte
                          ? AppColors.success
                          : const Color(0xFFB45309)))
                  .withValues(alpha: 0.3),
            ),
          ),
          child: Row(
            children: [
              if (_sending)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primary,
                  ),
                )
              else
                Icon(
                  _sentViaFonnte
                      ? Icons.mark_chat_read_rounded
                      : Icons.info_outline_rounded,
                  size: 18,
                  color: _sentViaFonnte
                      ? AppColors.success
                      : const Color(0xFFB45309),
                ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  _sending
                      ? 'Mengirim kode OTP ke WhatsApp via Fonnte...'
                      : (_deliveryNotice ??
                          'Kode OTP dikirim via WhatsApp (Fonnte).'),
                  style: AppTextStyles.caption.copyWith(
                    color: _sending
                        ? AppColors.primary
                        : (_sentViaFonnte
                            ? AppColors.success
                            : const Color(0xFF92400E)),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        Shake(trigger: _shake, child: _buildBoxes()),
        const SizedBox(height: AppSpacing.md),
        SizedBox(
          height: 28,
          child: Center(
            child: Text(
              _error ?? '',
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(color: AppColors.danger),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Center(
          child: canResend
              ? TextButton(
                  onPressed: _resend,
                  child: Text(
                    'Kirim ulang kode ke WhatsApp',
                    style:
                        AppTextStyles.label.copyWith(color: AppColors.primary),
                  ),
                )
              : Text(
                  'Kirim ulang kode dalam $_countdown',
                  style: AppTextStyles.bodySmall,
                ),
        ),
        const SizedBox(height: AppSpacing.lg),
        PinKeypad(
          onDigit: _onDigit,
          onBackspace: _onBackspace,
          enabled: !_blocked && !_sending,
        ),
        if (!_sentViaFonnte && !_sending) ...[
          const SizedBox(height: AppSpacing.sm),
          Center(
            child: Text(
              'Fallback demo (saat token Fonnte belum aktif): ${AuthConfig.demoOtp}',
              style: AppTextStyles.caption.copyWith(color: AppColors.textTertiary),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBoxes() {
    final hasError = _error != null;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < _length; i++)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            width: 58,
            height: 66,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadius.mdAll,
              border: Border.all(
                color: hasError
                    ? AppColors.danger
                    : (i == _code.length
                        ? AppColors.primary
                        : AppColors.border),
                width: i == _code.length ? 1.5 : 1,
              ),
            ),
            child: Text(
              i < _code.length ? _code[i] : '',
              style: AppTextStyles.displayMedium,
            ),
          ),
      ],
    );
  }
}
