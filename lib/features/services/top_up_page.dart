import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_dimens.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utils/currency_formatter.dart';
import '../../data/dummy/dummy_data.dart';
import '../../data/services/account_service.dart';
import '../../data/services/wallet_service.dart';
import '../../shared/dialogs/widgets/midtrans_snap_simulator_dialog.dart';
import '../../shared/widgets/payment_bank_logos.dart';
import '../../shared/widgets/payment_card_wallet_logos.dart';

/// Halaman Penuh 1: Isi Saldo FinPay bergaya Midtrans Snap modern
/// terintegrasi Midtrans Sandbox & WalletService (Bagian Ali).
class TopUpPage extends StatefulWidget {
  const TopUpPage({super.key});

  @override
  State<TopUpPage> createState() => _TopUpPageState();
}

class _TopUpPageState extends State<TopUpPage> {
  static const Color _snapNavy = Color(0xFF0A2652);
  static const Color _snapButtonDark = Color(0xFF333A48);
  static const Color _snapBlue = Color(0xFF1D4ED8);

  int _selectedAmount = 100000;
  bool _isProcessing = false;
  bool _showDetails = false;
  final TextEditingController _customAmountController =
      TextEditingController(text: '100000');

  final List<int> _presetAmounts = const [
    50000,
    100000,
    200000,
    500000,
    1000000,
  ];

  @override
  void dispose() {
    _customAmountController.dispose();
    super.dispose();
  }

  int get _effectiveAmount {
    final parsed = int.tryParse(
      _customAmountController.text
          .replaceAll('.', '')
          .replaceAll('Rp', '')
          .trim(),
    );
    return parsed ?? _selectedAmount;
  }

  String get _activeAccountPhone {
    final phone = AccountService.instance.currentUser.phoneNumber.trim();
    if (phone.isNotEmpty) return phone;
    return DummyData.phoneNumber.trim().isNotEmpty
        ? DummyData.phoneNumber
        : '-';
  }

  Future<void> _confirmTopUp({String? initialMethod}) async {
    if (_isProcessing) return;

    final amount = _effectiveAmount;
    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nominal top up harus lebih dari Rp 0.')),
      );
      return;
    }

    // Buka Midtrans Snap Payment Dialog dengan alur live Sandbox yang sama
    final bridgeResult = await showMidtransSnapSimulator(
      context,
      merchantTitle: 'FinPay Top Up',
      amount: amount,
      recipientLabel: 'Saldo FinPay Cash (${DummyData.userName})',
      initialMethod: initialMethod,
    );
    if (bridgeResult == null || !mounted) return;

    final timeFormatted = TimeOfDay.now().format(context);

    setState(() => _isProcessing = true);

    try {
      await WalletService.instance.confirmQrisTopUp(
        order: bridgeResult.order,
        timeFormatted: timeFormatted,
        allowSandboxDemo: bridgeResult.isDemoApproved,
      );
      final order = bridgeResult.order;

      if (!mounted) return;
      setState(() => _isProcessing = false);

      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: AppRadius.xlAll),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: const BoxDecoration(
                  color: AppColors.successLight,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  size: 52,
                  color: AppColors.success,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Top Up Midtrans Berhasil!',
                style: AppTextStyles.h2,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                CurrencyFormatter.rupiah(amount, withSign: true),
                style: AppTextStyles.displayLarge.copyWith(
                  color: AppColors.success,
                  fontSize: 28,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: BoxDecoration(
                  color: AppColors.primarySoft,
                  borderRadius: AppRadius.mdAll,
                ),
                child: Column(
                  children: [
                    Text(
                      'Order ID: ${order.orderId}',
                      style: AppTextStyles.labelSmall.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Metode: ${bridgeResult.paymentMethod} • SETTLEMENT',
                      style: AppTextStyles.caption,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'Saldo FinPay Cash kamu bertambah menjadi ${CurrencyFormatter.rupiah(DummyData.cashBalance)} via ${bridgeResult.paymentMethod}.',
                textAlign: TextAlign.center,
                style: AppTextStyles.bodySmall,
              ),
              const SizedBox(height: AppSpacing.xl),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    setState(() {});
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _snapNavy,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text(
                    'Selesai',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal memproses Top Up: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final amount = _effectiveAmount;

    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F9),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                clipBehavior: Clip.antiAlias,
                elevation: 10,
                shadowColor: const Color(0x1A0F172A),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildSnapHeaderWithTotalCard(amount),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildNominalInputSection(),
                          const SizedBox(height: 18),
                          Text(
                            'Metode pembayaran',
                            style: AppTextStyles.bodySmall.copyWith(
                              color: const Color(0xFF64748B),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 12),
                          _SnapMethodRow(
                            title: 'Transfer bank',
                            logos: const [
                              PaymentBankLogo(brand: PaymentBankBrand.bca),
                              PaymentBankLogo(brand: PaymentBankBrand.mandiri),
                              PaymentBankLogo(brand: PaymentBankBrand.bni),
                              PaymentBankLogo(brand: PaymentBankBrand.bri),
                              PaymentBankLogo(brand: PaymentBankBrand.permata),
                            ],
                            onTap: _isProcessing
                                ? null
                                : () => _confirmTopUp(initialMethod: 'bank'),
                          ),
                          const Divider(height: 24, color: Color(0xFFE2E8F0)),
                          _SnapMethodRow(
                            title: 'Kartu kredit/debit',
                            logos: const [
                              PaymentCardLogo(brand: PaymentCardBrand.visa),
                              PaymentCardLogo(
                                brand: PaymentCardBrand.mastercard,
                              ),
                              PaymentCardLogo(brand: PaymentCardBrand.jcb),
                              PaymentCardLogo(brand: PaymentCardBrand.amex),
                            ],
                            onTap: _isProcessing
                                ? null
                                : () => _confirmTopUp(initialMethod: 'kartu'),
                          ),
                          const Divider(height: 24, color: Color(0xFFE2E8F0)),
                          _SnapMethodRow(
                            title: 'GoPay/QRIS',
                            logos: const [
                              PaymentWalletLogo(brand: PaymentWalletBrand.gopay),
                              PaymentWalletLogo(brand: PaymentWalletBrand.qris),
                            ],
                            onTap: _isProcessing
                                ? null
                                : () => _confirmTopUp(initialMethod: 'qris'),
                          ),
                          const SizedBox(height: 20),
                          const Center(
                            child: MidtransSecurityFooter(
                              showCardBadges: false,
                            ),
                          ),
                          const SizedBox(height: 16),
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              onPressed: _isProcessing
                                  ? null
                                  : () => _confirmTopUp(),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _snapButtonDark,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 15,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              child: Text(
                                _isProcessing
                                    ? 'Memproses Midtrans...'
                                    : 'Konfirmasi Top Up ${CurrencyFormatter.rupiah(amount)}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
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

  Widget _buildSnapHeaderWithTotalCard(int amount) {
    return Stack(
      children: [
        Container(
          height: 118,
          color: _snapNavy,
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
          alignment: Alignment.topCenter,
          child: Row(
            children: [
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: Colors.white,
                  size: 18,
                ),
                tooltip: 'Kembali',
              ),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                ),
                alignment: Alignment.center,
                child: Text(
                  'FP',
                  style: AppTextStyles.label.copyWith(
                    color: _snapNavy,
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Isi Saldo FinPay',
                  style: AppTextStyles.h3.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  '● Midtrans',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 66, 16, 6),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x140F172A),
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Total',
                      style: AppTextStyles.caption.copyWith(
                        color: const Color(0xFF64748B),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    RichText(
                      text: TextSpan(
                        style: AppTextStyles.caption.copyWith(
                          color: const Color(0xFF64748B),
                        ),
                        children: [
                          const TextSpan(text: 'Saldo aktif '),
                          TextSpan(
                            text: CurrencyFormatter.rupiah(
                              DummyData.cashBalance,
                            ),
                            style: const TextStyle(
                              color: _snapBlue,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      CurrencyFormatter.rupiah(amount),
                      style: AppTextStyles.displayMedium.copyWith(
                        color: const Color(0xFF0F172A),
                        fontWeight: FontWeight.w800,
                        fontSize: 26,
                      ),
                    ),
                    InkWell(
                      onTap: () => setState(() => _showDetails = !_showDetails),
                      borderRadius: BorderRadius.circular(20),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          _showDetails
                              ? Icons.keyboard_arrow_up_rounded
                              : Icons.keyboard_arrow_down_rounded,
                          color: const Color(0xFF475569),
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  'Tujuan FinPay Cash • $_activeAccountPhone',
                  style: AppTextStyles.caption.copyWith(
                    color: const Color(0xFF94A3B8),
                    fontSize: 11,
                  ),
                ),
                if (_showDetails) ...[
                  const Divider(height: 16, color: Color(0xFFE2E8F0)),
                  _TopUpDetailRow(
                    label: 'Penerima',
                    value: DummyData.userName.isNotEmpty
                        ? DummyData.userName
                        : 'Pengguna FinPay',
                  ),
                  const _TopUpDetailRow(
                    label: 'Gateway',
                    value: 'Midtrans Sandbox Live',
                  ),
                  const _TopUpDetailRow(
                    label: 'Biaya Admin',
                    value: 'Gratis (Rp 0)',
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNominalInputSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Nominal Isi Saldo',
          style: AppTextStyles.caption.copyWith(
            color: const Color(0xFF475569),
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _customAmountController,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          style: AppTextStyles.h3.copyWith(
            color: _snapNavy,
            fontWeight: FontWeight.w800,
          ),
          decoration: InputDecoration(
            prefixText: 'Rp ',
            prefixStyle: AppTextStyles.h3.copyWith(
              color: const Color(0xFF64748B),
              fontWeight: FontWeight.w700,
            ),
            hintText: '100000',
            isDense: true,
            filled: true,
            fillColor: const Color(0xFFF8FAFC),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: _snapNavy, width: 1.5),
            ),
          ),
          onChanged: (val) {
            final n = int.tryParse(val);
            if (n != null) setState(() => _selectedAmount = n);
          },
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final amt in _presetAmounts)
              InkWell(
                onTap: () {
                  setState(() {
                    _selectedAmount = amt;
                    _customAmountController.text = amt.toString();
                  });
                },
                borderRadius: BorderRadius.circular(20),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _selectedAmount == amt
                        ? _snapNavy
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _selectedAmount == amt
                          ? _snapNavy
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Text(
                    CurrencyFormatter.rupiah(amt),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: _selectedAmount == amt
                          ? Colors.white
                          : const Color(0xFF334155),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _SnapMethodRow extends StatelessWidget {
  const _SnapMethodRow({
    required this.title,
    required this.logos,
    required this.onTap,
  });

  final String title;
  final List<Widget> logos;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTextStyles.body.copyWith(
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF1E293B),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: logos,
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: Color(0xFF64748B),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopUpDetailRow extends StatelessWidget {
  const _TopUpDetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: AppTextStyles.caption),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              style: AppTextStyles.caption.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
              textAlign: TextAlign.right,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
