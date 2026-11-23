import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../data/services/account_service.dart';

/// Menampilkan bottom sheet verifikasi **PIN Keamanan 6-Digit FinPay**
/// sebelum mengeksekusi transaksi finansial (Transfer, Tarik Tunai, dll).
///
/// Mengembalikan `true` jika PIN valid sesuai akun aktif, atau `false` jika dibatalkan.
Future<bool> showFinPayPinVerificationSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  String? amountText,
}) async {
  final verified = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _FinPayPinSheet(
      title: title,
      subtitle: subtitle,
      amountText: amountText,
    ),
  );
  return verified == true;
}

class _FinPayPinSheet extends StatefulWidget {
  const _FinPayPinSheet({
    required this.title,
    this.subtitle,
    this.amountText,
  });

  final String title;
  final String? subtitle;
  final String? amountText;

  @override
  State<_FinPayPinSheet> createState() => _FinPayPinSheetState();
}

class _FinPayPinSheetState extends State<_FinPayPinSheet> {
  String _pin = '';
  String? _errorMessage;

  String get _expectedPin {
    final userPin = AccountService.instance.currentUser.pin.trim();
    return userPin.length == 6 ? userPin : '123456';
  }

  void _onDigitTap(String digit) {
    if (_pin.length >= 6) return;
    setState(() {
      _errorMessage = null;
      _pin += digit;
    });

    if (_pin.length == 6) {
      if (_pin == _expectedPin) {
        Navigator.pop(context, true);
      } else {
        setState(() {
          _errorMessage = 'PIN FinPay salah. Silakan masukkan 6 digit PIN kamu.';
          _pin = '';
        });
      }
    }
  }

  void _onBackspace() {
    if (_pin.isEmpty) return;
    setState(() {
      _errorMessage = null;
      _pin = _pin.substring(0, _pin.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: AppRadius.pillAll,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const SizedBox(width: 40),
                  Row(
                    children: [
                      const Icon(
                        Icons.lock_rounded,
                        color: AppColors.primary,
                        size: 20,
                      ),
                      const SizedBox(width: 6),
                      Text(widget.title, style: AppTextStyles.h3),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context, false),
                  ),
                ],
              ),
              if (widget.subtitle != null && widget.subtitle!.isNotEmpty) ...[
                Text(
                  widget.subtitle!,
                  style: AppTextStyles.bodySmall
                      .copyWith(color: AppColors.textSecondary),
                  textAlign: TextAlign.center,
                ),
              ],
              if (widget.amountText != null &&
                  widget.amountText!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  widget.amountText!,
                  style: AppTextStyles.h2.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
              const SizedBox(height: 20),

              // 6 Indikator Titik PIN
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(6, (index) {
                  final filled = index < _pin.length;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: filled ? AppColors.primary : Colors.transparent,
                      border: Border.all(
                        color: _errorMessage != null
                            ? AppColors.danger
                            : (filled ? AppColors.primary : AppColors.border),
                        width: 2,
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 12),

              if (_errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    _errorMessage!,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.danger,
                      fontWeight: FontWeight.w600,
                    ),
                    textAlign: TextAlign.center,
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Masukkan 6 digit PIN keamanan akun ${AccountService.instance.currentUser.fullName}',
                    style: AppTextStyles.caption
                        .copyWith(color: AppColors.textSecondary),
                    textAlign: TextAlign.center,
                  ),
                ),

              const SizedBox(height: 8),

              // Keypad Numerik 0-9
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 300),
                child: Column(
                  children: [
                    _buildKeyRow(['1', '2', '3']),
                    const SizedBox(height: 10),
                    _buildKeyRow(['4', '5', '6']),
                    const SizedBox(height: 10),
                    _buildKeyRow(['7', '8', '9']),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        const SizedBox(width: 72, height: 52),
                        _PinKeyButton(
                          label: '0',
                          onTap: () => _onDigitTap('0'),
                        ),
                        SizedBox(
                          width: 72,
                          height: 52,
                          child: InkWell(
                            onTap: _onBackspace,
                            borderRadius: BorderRadius.circular(14),
                            child: const Icon(
                              Icons.backspace_outlined,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKeyRow(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: digits
          .map((d) => _PinKeyButton(label: d, onTap: () => _onDigitTap(d)))
          .toList(),
    );
  }
}

class _PinKeyButton extends StatelessWidget {
  const _PinKeyButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: SizedBox(
          width: 72,
          height: 52,
          child: Center(
            child: Text(
              label,
              style: AppTextStyles.h2.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ),
    );
  }
}
