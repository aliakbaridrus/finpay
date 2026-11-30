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
import '../../shared/widgets/app_card.dart';
import '../../shared/widgets/pill_badge.dart';

/// Halaman Penuh 1: Isi Saldo FinPay terintegrasi Midtrans Sandbox & WalletService (Bagian Ali).
class TopUpPage extends StatefulWidget {
  const TopUpPage({super.key});

  @override
  State<TopUpPage> createState() => _TopUpPageState();
}

class _TopUpPageState extends State<TopUpPage> {
  int _selectedAmount = 100000;
  bool _isProcessing = false;
  final TextEditingController _customAmountController =
      TextEditingController(text: '100000');
  String _expandedMethod = 'QRIS (Semua Bank & E-Wallet)';

  final List<int> _presetAmounts = [50000, 100000, 200000, 500000, 1000000];

  String get _activePhoneDigits {
    final raw = AccountService.instance.currentUser.phoneNumber.trim().isNotEmpty
        ? AccountService.instance.currentUser.phoneNumber
        : DummyData.phoneNumber;
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.isNotEmpty ? digits : '000000000000';
  }

  String get _formattedPhoneSpaced {
    final d = _activePhoneDigits;
    final buf = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i > 0 && i % 4 == 0) buf.write(' ');
      buf.write(d[i]);
    }
    return buf.toString();
  }

  List<Map<String, String>> get _vaMethods {
    final spacedPhone = _formattedPhoneSpaced;
    final rawPhone = _activePhoneDigits;
    final bcaVa = '88012 $spacedPhone';
    final mandiriVa = '88013 $spacedPhone';
    final briVa = '88014 $spacedPhone';
    final retailCode = 'FINPAY-$rawPhone';

    return [
      {
        'name': 'QRIS (Semua Bank & E-Wallet)',
        'code': 'QRIS-MIDTRANS-DYNAMIC',
        'bank': 'QRIS',
        'fee': 'Bebas Biaya • Instan 24 Jam via Midtrans QRIS',
        'steps':
            '1. Klik tombol Konfirmasi Top Up di bawah untuk membuat barcode QRIS\n2. Scan barcode QRIS dari m-BCA, Livin, BRImo, GoPay, OVO, atau DANA\n3. Konfirmasi pembayaran dan saldo FinPay otomatis masuk.',
      },
      {
        'name': 'BCA Virtual Account',
        'code': bcaVa,
        'bank': 'BCA',
        'fee': 'Bebas Biaya • Midtrans Sandbox',
        'steps':
            '1. Buka m-BCA > m-Transfer > BCA Virtual Account\n2. Masukkan nomor VA $bcaVa (atau gunakan nomor VA dinamis Midtrans)\n3. Masukkan nominal top up\n4. Masukkan PIN m-BCA & konfirmasi.',
      },
      {
        'name': 'Mandiri Virtual Account',
        'code': mandiriVa,
        'bank': 'Mandiri',
        'fee': 'Bebas Biaya • Midtrans Sandbox',
        'steps':
            '1. Buka Livin by Mandiri > Bayar > Multipayment\n2. Pilih FinPay Top Up (88013)\n3. Masukkan nomor VA $mandiriVa & nominal\n4. Konfirmasi transaksi.',
      },
      {
        'name': 'BRI Virtual Account (BRIVA)',
        'code': briVa,
        'bank': 'BRI',
        'fee': 'Bebas Biaya • Midtrans Sandbox',
        'steps':
            '1. Buka BRImo > Pembayaran > BRIVA\n2. Masukkan nomor BRIVA $briVa\n3. Masukkan nominal & konfirmasi dengan PIN.',
      },
      {
        'name': 'Indomaret / Alfamart',
        'code': retailCode,
        'bank': 'Retail',
        'fee': 'Biaya Admin Rp 1.500 • Midtrans Sandbox',
        'steps':
            '1. Tunjukkan kode $retailCode ke kasir Indomaret/Alfamart\n2. Sebutkan nominal top up\n3. Kasir akan memproses dan berikan bukti struk.',
      },
    ];
  }

  @override
  void dispose() {
    _customAmountController.dispose();
    super.dispose();
  }

  Future<void> _confirmTopUp() async {
    if (_isProcessing) return;

    final amount = int.tryParse(
          _customAmountController.text
              .replaceAll('.', '')
              .replaceAll('Rp', '')
              .trim(),
        ) ??
        _selectedAmount;

    if (amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Nominal top up harus lebih dari Rp 0.')),
      );
      return;
    }

    // Buka 3-screen Midtrans Snap Simulator sebagai jembatan pembayaran Top Up
    final bridgeResult = await showMidtransSnapSimulator(
      context,
      merchantTitle: 'FinPay Top Up',
      amount: amount,
      recipientLabel: 'Saldo FinPay Cash (${DummyData.userName})',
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
                'Top Up Midtrans Berhasil! 🎉',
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
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: const StadiumBorder(),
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
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: AppColors.textPrimary,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text('Isi Saldo FinPay', style: AppTextStyles.h2),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(
              Icons.receipt_long_rounded,
              color: AppColors.primary,
            ),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Membuka riwayat isi saldo...')),
              );
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.page),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Banner Saldo Aktif Hero Card
            Container(
              padding: const EdgeInsets.all(AppSpacing.xl),
              decoration: BoxDecoration(
                gradient: AppColors.balanceGradient,
                borderRadius: AppRadius.xlAll,
                boxShadow: AppShadows.glow(AppColors.primary),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.account_balance_wallet_rounded,
                            color: Colors.white70,
                            size: 16,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'SALDO CASH AKTIF',
                            style: AppTextStyles.labelSmall.copyWith(
                              color: Colors.white.withValues(alpha: 0.85),
                              letterSpacing: 1,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        CurrencyFormatter.rupiah(DummyData.cashBalance),
                        style: AppTextStyles.displayLarge.copyWith(
                          color: Colors.white,
                          fontSize: 28,
                        ),
                      ),
                    ],
                  ),
                  const PillBadge(
                    label: '● Midtrans Ready',
                    backgroundColor: Colors.white24,
                    foregroundColor: Colors.white,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.section),

            // Pilihan Nominal Top Up & Custom Field Card
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Nominal Isi Saldo', style: AppTextStyles.h3),
                  const SizedBox(height: AppSpacing.sm),
                  TextField(
                    controller: _customAmountController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: AppTextStyles.h2.copyWith(color: AppColors.primary),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(
                        Icons.payments_rounded,
                        color: AppColors.primary,
                      ),
                      labelText: 'Masukkan Nominal (Rp)',
                      border: OutlineInputBorder(borderRadius: AppRadius.mdAll),
                      filled: true,
                      fillColor: AppColors.primarySoft,
                    ),
                    onChanged: (val) {
                      final n = int.tryParse(val);
                      if (n != null) setState(() => _selectedAmount = n);
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: AppSpacing.sm,
                    children: [
                      for (final amt in _presetAmounts)
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedAmount = amt;
                              _customAmountController.text = amt.toString();
                            });
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: _selectedAmount == amt
                                  ? AppColors.primary
                                  : AppColors.surface,
                              borderRadius: AppRadius.pillAll,
                              border: Border.all(
                                color: _selectedAmount == amt
                                    ? AppColors.primary
                                    : AppColors.border,
                              ),
                              boxShadow: _selectedAmount == amt
                                  ? AppShadows.glow(AppColors.primary)
                                  : null,
                            ),
                            child: Text(
                              CurrencyFormatter.rupiah(amt),
                              style: AppTextStyles.label.copyWith(
                                color: _selectedAmount == amt
                                    ? Colors.white
                                    : AppColors.textPrimary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.section),

            // Accordion Pilihan Metode Top Up
            Text(
              'Metode Pembayaran (Midtrans Sandbox VA & Retail)',
              style: AppTextStyles.h3,
            ),
            const SizedBox(height: AppSpacing.sm),

            for (final m in _vaMethods) ...[
              AppCard(
                padding: EdgeInsets.zero,
                child: ExpansionTile(
                  key: Key(m['name']!),
                  initiallyExpanded: _expandedMethod == m['name'],
                  onExpansionChanged: (expanded) {
                    if (expanded) setState(() => _expandedMethod = m['name']!);
                  },
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      color: AppColors.primaryLight,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.account_balance_rounded,
                      color: AppColors.primary,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    m['name']!,
                    style:
                        AppTextStyles.body.copyWith(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Text(
                    m['fee']!,
                    style: AppTextStyles.caption.copyWith(
                      color: AppColors.success,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        0,
                        AppSpacing.lg,
                        AppSpacing.lg,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Divider(color: AppColors.border),
                          const SizedBox(height: AppSpacing.sm),
                          Container(
                            padding: const EdgeInsets.all(AppSpacing.md),
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius: AppRadius.mdAll,
                              border: Border.all(
                                color:
                                    AppColors.primary.withValues(alpha: 0.2),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'NOMOR VIRTUAL ACCOUNT',
                                      style: AppTextStyles.caption.copyWith(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      m['code']!,
                                      style: AppTextStyles.h3.copyWith(
                                        color: AppColors.primary,
                                        letterSpacing: 1,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ],
                                ),
                                ElevatedButton.icon(
                                  onPressed: () {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Nomor VA ${m['code']} berhasil disalin!',
                                        ),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.copy_rounded,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                  label: const Text(
                                    'Salin',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    shape: const StadiumBorder(),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: AppSpacing.md),
                          Text(
                            'Tata Cara Transfer:',
                            style: AppTextStyles.label
                                .copyWith(fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(
                            m['steps']!,
                            style:
                                AppTextStyles.bodySmall.copyWith(height: 1.6),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],

            const SizedBox(height: AppSpacing.xl),

            // Submit Button
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _isProcessing ? null : _confirmTopUp,
                icon: const Icon(
                  Icons.add_circle_outline_rounded,
                  color: Colors.white,
                ),
                label: Text(
                  _isProcessing
                      ? 'Memproses ke Midtrans Sandbox...'
                      : 'Konfirmasi Top Up ${CurrencyFormatter.rupiah(_selectedAmount)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Colors.white,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: const StadiumBorder(),
                  elevation: 4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
