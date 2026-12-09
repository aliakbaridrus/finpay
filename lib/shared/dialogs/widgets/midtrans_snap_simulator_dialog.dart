import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../data/models/qris_model.dart';
import '../../../data/services/account_service.dart';
import '../../../data/services/midtrans_service.dart';
import '../../../data/services/qris_service.dart';
import '../../../data/services/transaction_service.dart';
import '../../widgets/payment_bank_logos.dart';
import '../../widgets/payment_card_wallet_logos.dart';

/// Hasil transaksi dari jendela Midtrans Snap Simulator (sebagai jembatan pembayaran).
class MidtransSnapBridgeResult {
  const MidtransSnapBridgeResult({
    required this.order,
    required this.paymentMethod,
    this.isDemoApproved = false,
  });

  final MidtransOrderResult order;
  final String paymentMethod;
  final bool isDemoApproved;
}

/// Menampilkan dialog **Midtrans Snap Payment Simulator** (3 layar interaktif:
/// Metode Pembayaran, Kartu Kredit/Debit, GoPay/QRIS, & Transfer Bank VA)
/// sebagai jembatan pembayaran Transfer & Top Up FinPay.
Future<MidtransSnapBridgeResult?> showMidtransSnapSimulator(
  BuildContext context, {
  required String merchantTitle,
  required int amount,
  String? recipientLabel,
  String? initialMethod,
  String? lockedBankName,
}) {
  return showDialog<MidtransSnapBridgeResult>(
    context: context,
    barrierDismissible: false,
    builder: (context) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: _MidtransSnapModal(
          merchantTitle: merchantTitle,
          amount: amount,
          recipientLabel: recipientLabel,
          initialMethod: initialMethod,
          lockedBankName: lockedBankName,
        ),
      ),
    ),
  );
}

enum _SnapStep { methods, creditCard, gopayQris, bankTransfer }

class _MidtransSnapModal extends StatefulWidget {
  const _MidtransSnapModal({
    required this.merchantTitle,
    required this.amount,
    this.recipientLabel,
    this.initialMethod,
    this.lockedBankName,
  });

  final String merchantTitle;
  final int amount;
  final String? recipientLabel;
  final String? initialMethod;
  final String? lockedBankName;

  @override
  State<_MidtransSnapModal> createState() => _MidtransSnapModalState();
}

class _MidtransSnapModalState extends State<_MidtransSnapModal> {
  static const Color _snapNavy = Color(0xFF0A2652);
  static const Color _snapButtonDark = Color(0xFF333A48);
  static const Color _snapBlue = Color(0xFF1D4ED8);

  late _SnapStep _step;
  late String _orderId;
  bool _showOrderDetails = false;
  bool _showHowToPay = false;
  bool _saveCard = true;
  bool _isSettling = false;
  bool _isCreatingCharge = false;
  String _selectedBank = 'BCA';
  int _remainingSeconds = 59 * 60 + 32;
  Timer? _countdownTimer;
  MidtransOrderResult? _liveOrder;
  String? _liveOrderMethod;
  String? _statusNotice;

  final TextEditingController _cardNumberController =
      TextEditingController(text: '4811-1111-1111-1114');
  final TextEditingController _cardExpiryController =
      TextEditingController(text: '12/28');
  final TextEditingController _cardCvvController =
      TextEditingController(text: '123');

  @override
  void initState() {
    super.initState();
    final ts = DateTime.now().millisecondsSinceEpoch.toString();
    _orderId = 'FPX-${ts.substring(ts.length - 8)}';

    final lockedBank = widget.lockedBankName?.trim();
    if (lockedBank != null && lockedBank.isNotEmpty) {
      _selectedBank = _normalizeBankCode(lockedBank);
      _step = _SnapStep.bankTransfer;
      _ensureLiveCharge('$_selectedBank Virtual Account');
    } else {
      final lower = (widget.initialMethod ?? '').toLowerCase();
      if (lower.contains('qris') || lower.contains('gopay')) {
        _step = _SnapStep.gopayQris;
        _ensureLiveCharge('GoPay/QRIS');
      } else if (lower.contains('kartu') || lower.contains('card')) {
        _step = _SnapStep.creditCard;
      } else if (lower.contains('bank') || lower.contains('va')) {
        _step = _SnapStep.bankTransfer;
        _ensureLiveCharge('$_selectedBank Virtual Account');
      } else {
        _step = _SnapStep.methods;
      }
    }

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_remainingSeconds > 0) {
        setState(() => _remainingSeconds--);
      }
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _cardNumberController.dispose();
    _cardExpiryController.dispose();
    _cardCvvController.dispose();
    super.dispose();
  }

  String get _countdownText {
    final h = (_remainingSeconds ~/ 3600).toString().padLeft(2, '0');
    final m = ((_remainingSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (_remainingSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String get _selectedVaNumber {
    if (_liveOrder != null &&
        _liveOrderMethod == '$_selectedBank Virtual Account' &&
        _liveOrder!.vaNumber.trim().isNotEmpty) {
      return _liveOrder!.vaNumber;
    }
    final cleanPhone = AccountService.instance.currentUser.phoneNumber
        .replaceAll(RegExp(r'[^0-9]'), '');
    final suffix = cleanPhone.isNotEmpty ? cleanPhone : '081234567890';
    return switch (_selectedBank) {
      'BCA' => '88012 $suffix',
      'Mandiri' => '88013 $suffix',
      'BNI' => '88015 $suffix',
      'BRI' => '88014 $suffix',
      _ => '88016 $suffix',
    };
  }

  QrisPayload get _bridgeQrisPayload {
    return QrisPayload(
      merchantName: widget.merchantTitle,
      merchantCity: 'Jakarta',
      nmid: QrisService.instance.myNmid,
      merchantCategoryCode: '6012',
      amount: widget.amount,
      referenceLabel: _orderId,
      terminalLabel: 'MIDTRANS',
    );
  }

  Future<MidtransOrderResult?> _ensureLiveCharge(String methodLabel) async {
    if (!FirebaseFirestoreConfig.isConfigured) return null;
    if (_liveOrder != null && _liveOrderMethod == methodLabel) {
      return _liveOrder;
    }
    if (_isCreatingCharge) return _liveOrder;

    if (mounted) {
      setState(() {
        _isCreatingCharge = true;
        _statusNotice = null;
      });
    }

    final activeUser = AccountService.instance.currentUser;
    final order = await MidtransService.instance.createSnapTransaction(
      userId: FirebaseFirestoreConfig.defaultUserId,
      customerName:
          activeUser.fullName.isNotEmpty ? activeUser.fullName : 'FinPay User',
      customerPhone: activeUser.phoneNumber.isNotEmpty
          ? activeUser.phoneNumber
          : '081234567890',
      customerEmail: activeUser.email,
      amount: widget.amount,
      paymentMethod: methodLabel,
    );

    if (!mounted) return order;
    setState(() {
      _liveOrder = order;
      _liveOrderMethod = methodLabel;
      _orderId = order.orderId;
      _isCreatingCharge = false;
    });
    return order;
  }

  Future<void> _completePayment(
    String methodLabel, {
    bool forceDemoSettlement = false,
  }) async {
    if (_isSettling) return;
    setState(() {
      _isSettling = true;
      _statusNotice = null;
    });

    final activeUser = AccountService.instance.currentUser;
    final order = (_liveOrder != null && _liveOrderMethod == methodLabel)
        ? _liveOrder!
        : await MidtransService.instance.createSnapTransaction(
            userId: FirebaseFirestoreConfig.defaultUserId,
            customerName: activeUser.fullName,
            customerPhone: activeUser.phoneNumber,
            customerEmail: activeUser.email,
            amount: widget.amount,
            paymentMethod: methodLabel,
          );

    if (!mounted) return;
    _liveOrder = order;
    _liveOrderMethod = methodLabel;
    _orderId = order.orderId;

    if (forceDemoSettlement ||
        !FirebaseFirestoreConfig.isConfigured ||
        order.isSettled) {
      Navigator.pop(
        context,
        MidtransSnapBridgeResult(
          order: order.copyWith(status: 'settlement'),
          paymentMethod: methodLabel,
          isDemoApproved: forceDemoSettlement,
        ),
      );
      return;
    }

    // Cek status pembayaran live ke Midtrans Sandbox API
    final liveStatus =
        await MidtransService.instance.checkPaymentStatus(order.orderId);
    if (!mounted) return;

    if (liveStatus == 'settlement' || liveStatus == 'capture') {
      Navigator.pop(
        context,
        MidtransSnapBridgeResult(
          order: order.copyWith(status: liveStatus),
          paymentMethod: methodLabel,
        ),
      );
      return;
    }

    setState(() {
      _isSettling = false;
      _liveOrder = order.copyWith(status: liveStatus);
      _statusNotice =
          'Tagihan ${order.orderId} sudah tercatat di Midtrans Sandbox '
          '(status: ${liveStatus.toUpperCase()}). Bayar melalui '
          'simulator.sandbox.midtrans.com lalu tekan "Saya sudah bayar" lagi, '
          'atau gunakan tombol Mode Demo di bawah.';
    });
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      elevation: 16,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildTopHeaderWithTotalCard(),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: switch (_step) {
                _SnapStep.methods => _buildMethodsStep(),
                _SnapStep.creditCard => _buildCreditCardStep(),
                _SnapStep.gopayQris => _buildGopayQrisStep(),
                _SnapStep.bankTransfer => _buildBankTransferStep(),
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopHeaderWithTotalCard() {
    final timerPrefix =
        _step == _SnapStep.methods ? 'Pilih dalam' : 'Bayar dalam';

    return Stack(
      children: [
        Container(
          height: 112,
          color: _snapNavy,
          padding: const EdgeInsets.fromLTRB(18, 16, 12, 0),
          alignment: Alignment.topCenter,
          child: Row(
            children: [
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
                  widget.merchantTitle,
                  style: AppTextStyles.h3.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              IconButton(
                onPressed: _isSettling ? null : () => Navigator.pop(context),
                icon: const Icon(
                  Icons.close_rounded,
                  color: Colors.white,
                  size: 20,
                ),
                tooltip: 'Tutup',
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 66, 16, 4),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x16000000),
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
                          fontSize: 11.5,
                        ),
                        children: [
                          TextSpan(text: '$timerPrefix '),
                          TextSpan(
                            text: _countdownText,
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
                const SizedBox(height: 6),
                InkWell(
                  onTap: () =>
                      setState(() => _showOrderDetails = !_showOrderDetails),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        CurrencyFormatter.rupiah(widget.amount),
                        style: AppTextStyles.h1.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      Icon(
                        _showOrderDetails
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        color: const Color(0xFF475569),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Order ID #$_orderId',
                  style: AppTextStyles.caption.copyWith(
                    color: const Color(0xFF94A3B8),
                    fontSize: 11,
                  ),
                ),
                if (_showOrderDetails) ...[
                  const Divider(height: 18, color: Color(0xFFE2E8F0)),
                  if (widget.recipientLabel != null)
                    _DetailRow(
                      label: 'Tujuan',
                      value: widget.recipientLabel!,
                    ),
                  const _DetailRow(
                    label: 'Jembatan Gateway',
                    value: 'Midtrans Sandbox Snap',
                  ),
                  const _DetailRow(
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

  Widget _buildMethodsStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Metode pembayaran',
          style: AppTextStyles.bodySmall.copyWith(
            color: const Color(0xFF64748B),
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        _MethodOptionTile(
          title: 'Transfer bank',
          badges: const [
            PaymentBankLogo(brand: PaymentBankBrand.bca),
            PaymentBankLogo(brand: PaymentBankBrand.mandiri),
            PaymentBankLogo(brand: PaymentBankBrand.bni),
            PaymentBankLogo(brand: PaymentBankBrand.bri),
            PaymentBankLogo(brand: PaymentBankBrand.permata),
          ],
          onTap: () {
            setState(() {
              _step = _SnapStep.bankTransfer;
              _statusNotice = null;
            });
            _ensureLiveCharge('$_selectedBank Virtual Account');
          },
        ),
        const Divider(height: 24, color: Color(0xFFE2E8F0)),
        _MethodOptionTile(
          title: 'Kartu kredit/debit',
          badges: const [
            PaymentCardLogo(brand: PaymentCardBrand.visa),
            PaymentCardLogo(brand: PaymentCardBrand.mastercard),
            PaymentCardLogo(brand: PaymentCardBrand.jcb),
            PaymentCardLogo(brand: PaymentCardBrand.amex),
          ],
          onTap: () => setState(() {
            _step = _SnapStep.creditCard;
            _statusNotice = null;
          }),
        ),
        const Divider(height: 24, color: Color(0xFFE2E8F0)),
        _MethodOptionTile(
          title: 'GoPay/QRIS',
          badges: const [
            PaymentWalletLogo(brand: PaymentWalletBrand.gopay),
            PaymentWalletLogo(brand: PaymentWalletBrand.qris),
          ],
          onTap: () {
            setState(() {
              _step = _SnapStep.gopayQris;
              _statusNotice = null;
            });
            _ensureLiveCharge('GoPay/QRIS');
          },
        ),
        const SizedBox(height: 16),
        const Center(
          child: MidtransSecurityFooter(showCardBadges: false),
        ),
      ],
    );
  }

  Widget _buildCreditCardStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => setState(() => _step = _SnapStep.methods),
          child: Row(
            children: [
              const Icon(Icons.arrow_back_rounded, size: 18),
              const SizedBox(width: 8),
              Text(
                'Kartu kredit/debit',
                style: AppTextStyles.h3.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Nomor kartu',
              style: AppTextStyles.caption.copyWith(
                fontWeight: FontWeight.w600,
                color: const Color(0xFF475569),
              ),
            ),
            const Row(
              children: [
                PaymentCardLogo(brand: PaymentCardBrand.visa, compact: true),
                SizedBox(width: 4),
                PaymentCardLogo(
                  brand: PaymentCardBrand.mastercard,
                  compact: true,
                ),
                SizedBox(width: 4),
                PaymentCardLogo(brand: PaymentCardBrand.jcb, compact: true),
                SizedBox(width: 4),
                PaymentCardLogo(brand: PaymentCardBrand.amex, compact: true),
              ],
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _cardNumberController,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: '0000-0000-0000-0000',
            isDense: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Masa berlaku',
                    style: AppTextStyles.caption.copyWith(
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF475569),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _cardExpiryController,
                    decoration: InputDecoration(
                      hintText: 'MM/YY',
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CVV',
                    style: AppTextStyles.caption.copyWith(
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF475569),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _cardCvvController,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      hintText: '•••',
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Checkbox(
                value: _saveCard,
                activeColor: _snapNavy,
                onChanged: (v) => setState(() => _saveCard = v ?? true),
              ),
            ),
            const SizedBox(width: 8),
            Text('Simpan kartu ini', style: AppTextStyles.bodySmall),
          ],
        ),
        const SizedBox(height: 18),
        const Center(child: MidtransSecurityFooter()),
        const SizedBox(height: 12),
        if (_statusNotice != null) ...[
          _buildPendingStatusBanner('Kartu Kredit/Debit Midtrans'),
          const SizedBox(height: 10),
        ],
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isSettling
                ? null
                : () => _completePayment('Kartu Kredit/Debit Midtrans'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _snapButtonDark,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              _isSettling ? 'Memproses Midtrans...' : 'Bayar sekarang',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGopayQrisStep() {
    final qrisPayload = _bridgeQrisPayload;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            InkWell(
              onTap: () => setState(() => _step = _SnapStep.methods),
              child: Row(
                children: [
                  const Icon(Icons.arrow_back_rounded, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    'GoPay',
                    style: AppTextStyles.h3.copyWith(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
            const PaymentWalletLogo(
              brand: PaymentWalletBrand.gopay,
              bordered: false,
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Center(
          child: PaymentWalletLogo(
            brand: PaymentWalletBrand.qris,
            bordered: false,
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: QrImageView(
              data: qrisPayload.encode(),
              size: 168,
              backgroundColor: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            'NMID: ${qrisPayload.nmid}',
            style: AppTextStyles.caption.copyWith(
              color: const Color(0xFF64748B),
              fontSize: 11,
            ),
          ),
        ),
        const SizedBox(height: 10),
        InkWell(
          onTap: () => setState(() => _showHowToPay = !_showHowToPay),
          child: Row(
            children: [
              const Icon(Icons.help_rounded, color: _snapBlue, size: 16),
              const SizedBox(width: 6),
              Text(
                'Cara bayar',
                style: AppTextStyles.label.copyWith(
                  color: _snapBlue,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                _showHowToPay
                    ? Icons.keyboard_arrow_up_rounded
                    : Icons.unfold_more_rounded,
                color: _snapBlue,
                size: 16,
              ),
            ],
          ),
        ),
        if (_showHowToPay) ...[
          const SizedBox(height: 6),
          Text(
            '1. Pindai kode QRIS di atas melalui GoPay, FinPay, atau m-Banking.\n'
            '2. Pastikan nominal ${CurrencyFormatter.rupiah(widget.amount)} sudah sesuai.\n'
            '3. Klik "Saya sudah bayar" untuk menyelesaikan jembatan Midtrans Sandbox.',
            style: AppTextStyles.caption.copyWith(height: 1.5),
          ),
        ],
        const SizedBox(height: 14),
        if (_liveOrder != null &&
            _liveOrderMethod == 'GoPay/QRIS' &&
            _liveOrder!.redirectUrl.contains('midtrans.com')) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    'QR URL Midtrans Sandbox siap disimulasikan',
                    style: TextStyle(fontSize: 11, color: Color(0xFF334155)),
                  ),
                ),
                TextButton(
                  onPressed: () {
                    Clipboard.setData(
                      ClipboardData(text: _liveOrder!.redirectUrl),
                    );
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'QR URL Midtrans disalin! Tempel di simulator.sandbox.midtrans.com',
                        ),
                      ),
                    );
                  },
                  child: const Text(
                    'Salin QR URL',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: _snapBlue,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (_statusNotice != null) ...[
          _buildPendingStatusBanner('GoPay/QRIS'),
          const SizedBox(height: 10),
        ],
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isSettling || _isCreatingCharge
                ? null
                : () => _completePayment('GoPay/QRIS'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _snapButtonDark,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              _isCreatingCharge
                  ? 'Membuat tagihan Midtrans...'
                  : (_isSettling
                      ? 'Memverifikasi Midtrans...'
                      : 'Saya sudah bayar'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
        ),
      ],
    );
  }

  String _normalizeBankCode(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('bca')) return 'BCA';
    if (lower.contains('mandiri')) return 'Mandiri';
    if (lower.contains('bni')) return 'BNI';
    if (lower.contains('bri')) return 'BRI';
    if (lower.contains('permata')) return 'Permata';
    return raw.replaceFirst(RegExp(r'^bank\s+', caseSensitive: false), '').trim();
  }

  Widget _buildBankTransferStep() {
    const banks = ['BCA', 'Mandiri', 'BNI', 'BRI', 'Permata'];
    final isLockedBank = (widget.lockedBankName ?? '').trim().isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isLockedBank)
          Row(
            children: [
              const Icon(
                Icons.account_balance_rounded,
                size: 18,
                color: _snapNavy,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Transfer FinPay ke Bank $_selectedBank',
                  style: AppTextStyles.h3.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              PaymentBankLogo.fromCode(_selectedBank),
            ],
          )
        else ...[
          InkWell(
            onTap: () => setState(() => _step = _SnapStep.methods),
            child: Row(
              children: [
                const Icon(Icons.arrow_back_rounded, size: 18),
                const SizedBox(width: 8),
                Text(
                  'Transfer bank',
                  style: AppTextStyles.h3.copyWith(fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final bank in banks)
                InkWell(
                  onTap: () {
                    setState(() {
                      _selectedBank = bank;
                      _statusNotice = null;
                    });
                    _ensureLiveCharge('$bank Virtual Account');
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _selectedBank == bank
                          ? const Color(0xFFEFF6FF)
                          : Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _selectedBank == bank
                            ? _snapNavy
                            : const Color(0xFFE2E8F0),
                        width: _selectedBank == bank ? 1.8 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PaymentBankLogo.fromCode(bank, compact: true),
                        if (_selectedBank == bank) ...[
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.check_circle_rounded,
                            size: 14,
                            color: _snapNavy,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Nomor Virtual Account $_selectedBank',
                      style: AppTextStyles.caption,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _selectedVaNumber,
                      style: AppTextStyles.h3.copyWith(
                        color: _snapNavy,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: _selectedVaNumber));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('No. VA $_selectedBank disalin!'),
                      duration: const Duration(seconds: 2),
                    ),
                  );
                },
                child: const Text(
                  'Salin',
                  style: TextStyle(
                    color: _snapBlue,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (_statusNotice != null) ...[
          _buildPendingStatusBanner('$_selectedBank Virtual Account'),
          const SizedBox(height: 10),
        ],
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isSettling || _isCreatingCharge
                ? null
                : () => _completePayment('$_selectedBank Virtual Account'),
            style: ElevatedButton.styleFrom(
              backgroundColor: _snapButtonDark,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              _isCreatingCharge
                  ? 'Membuat No. VA Midtrans...'
                  : (_isSettling
                      ? 'Memverifikasi Midtrans...'
                      : 'Saya sudah bayar'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPendingStatusBanner(String methodLabel) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _statusNotice ?? '',
            style: AppTextStyles.caption.copyWith(
              color: const Color(0xFF92400E),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _isSettling
                  ? null
                  : () => _completePayment(
                        methodLabel,
                        forceDemoSettlement: true,
                      ),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF92400E),
                side: const BorderSide(color: Color(0xFFF59E0B)),
                padding: const EdgeInsets.symmetric(vertical: 8),
              ),
              child: const Text(
                'Selesaikan Mode Demo (Tanpa Simulator Web)',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MethodOptionTile extends StatelessWidget {
  const _MethodOptionTile({
    required this.title,
    required this.badges,
    required this.onTap,
  });

  final String title;
  final List<Widget> badges;
  final VoidCallback onTap;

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
                    children: badges,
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

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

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
