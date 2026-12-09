import 'package:flutter/material.dart';

/// Jenis jaringan kartu kredit/debit.
enum PaymentCardBrand { visa, mastercard, jcb, amex }

/// Logo jaringan kartu kredit/debit bergaya Midtrans Snap (VISA, Mastercard, JCB, AMEX).
class PaymentCardLogo extends StatelessWidget {
  const PaymentCardLogo({
    super.key,
    required this.brand,
    this.compact = false,
  });

  final PaymentCardBrand brand;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final height = compact ? 18.0 : 26.0;
    final horizontalPadding = compact ? 4.0 : 7.0;

    return Container(
      height: height,
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      decoration: BoxDecoration(
        color: brand == PaymentCardBrand.amex
            ? const Color(0xFF006FCF)
            : Colors.white,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: brand == PaymentCardBrand.amex
              ? const Color(0xFF006FCF)
              : const Color(0xFFE2E8F0),
        ),
      ),
      alignment: Alignment.center,
      child: switch (brand) {
        PaymentCardBrand.visa => _buildVisa(),
        PaymentCardBrand.mastercard => _buildMastercard(),
        PaymentCardBrand.jcb => _buildJcb(),
        PaymentCardBrand.amex => _buildAmex(),
      },
    );
  }

  Widget _buildVisa() {
    return Text(
      'VISA',
      style: TextStyle(
        color: const Color(0xFF1A1F71),
        fontWeight: FontWeight.w900,
        fontStyle: FontStyle.italic,
        fontSize: compact ? 8.5 : 11,
        letterSpacing: 0.4,
      ),
    );
  }

  Widget _buildMastercard() {
    final diameter = compact ? 10.0 : 14.0;
    final overlap = compact ? 6.0 : 8.5;
    return SizedBox(
      width: diameter + overlap,
      height: diameter,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            child: Container(
              width: diameter,
              height: diameter,
              decoration: const BoxDecoration(
                color: Color(0xFFEB001B),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            left: overlap,
            child: Container(
              width: diameter,
              height: diameter,
              decoration: BoxDecoration(
                color: const Color(0xFFF79E1B).withValues(alpha: 0.92),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildJcb() {
    final barW = compact ? 5.5 : 7.5;
    final barH = compact ? 11.0 : 15.0;
    final fontSize = compact ? 6.0 : 7.5;

    Widget stripe(Color color, String letter) {
      return Container(
        width: barW,
        height: barH,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(1.5),
        ),
        alignment: Alignment.center,
        child: Text(
          letter,
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: fontSize,
            height: 1,
          ),
        ),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        stripe(const Color(0xFF0E4C96), 'J'),
        const SizedBox(width: 1),
        stripe(const Color(0xFFCC002B), 'C'),
        const SizedBox(width: 1),
        stripe(const Color(0xFF007B40), 'B'),
      ],
    );
  }

  Widget _buildAmex() {
    return Text(
      'AMEX',
      style: TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w900,
        fontSize: compact ? 7.0 : 8.5,
        letterSpacing: 0.3,
      ),
    );
  }
}

/// Jenis logo e-wallet / QRIS.
enum PaymentWalletBrand { gopay, qris }

/// Logo GoPay dan QRIS bergaya Midtrans Snap.
class PaymentWalletLogo extends StatelessWidget {
  const PaymentWalletLogo({
    super.key,
    required this.brand,
    this.compact = false,
    this.bordered = true,
  });

  final PaymentWalletBrand brand;
  final bool compact;
  final bool bordered;

  @override
  Widget build(BuildContext context) {
    final child = switch (brand) {
      PaymentWalletBrand.gopay => _buildGoPay(),
      PaymentWalletBrand.qris => _buildQris(),
    };

    if (!bordered) return child;

    return Container(
      height: compact ? 22 : 26,
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      alignment: Alignment.center,
      child: child,
    );
  }

  Widget _buildGoPay() {
    final dotSize = compact ? 11.0 : 13.0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: dotSize,
          height: dotSize,
          decoration: const BoxDecoration(
            color: Color(0xFF00AED6),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Container(
            width: dotSize * 0.45,
            height: dotSize * 0.45,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
            ),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          'gopay',
          style: TextStyle(
            color: const Color(0xFF0F172A),
            fontWeight: FontWeight.w800,
            fontSize: compact ? 9.5 : 11,
            letterSpacing: -0.2,
          ),
        ),
      ],
    );
  }

  Widget _buildQris() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.qr_code_2_rounded,
          size: compact ? 12 : 14,
          color: const Color(0xFF0F172A),
        ),
        const SizedBox(width: 3),
        Text(
          'QRIS',
          style: TextStyle(
            color: const Color(0xFF0F172A),
            fontWeight: FontWeight.w900,
            fontSize: compact ? 9.5 : 11,
            letterSpacing: 1.0,
          ),
        ),
      ],
    );
  }
}

/// Strip badge keamanan 3DS + teks `Secure payments by Midtrans` seperti desain Snap resmi.
class MidtransSecurityFooter extends StatelessWidget {
  const MidtransSecurityFooter({
    super.key,
    this.showCardBadges = true,
  });

  final bool showCardBadges;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showCardBadges) ...[
          const Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              PaymentCardLogo(brand: PaymentCardBrand.visa, compact: true),
              PaymentCardLogo(
                brand: PaymentCardBrand.mastercard,
                compact: true,
              ),
              PaymentCardLogo(brand: PaymentCardBrand.jcb, compact: true),
              PaymentCardLogo(brand: PaymentCardBrand.amex, compact: true),
            ],
          ),
          const SizedBox(height: 6),
        ],
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.lock_outline_rounded,
              size: 12,
              color: Color(0xFF94A3B8),
            ),
            SizedBox(width: 4),
            Text(
              'Secure payments by Midtrans',
              style: TextStyle(
                color: Color(0xFF94A3B8),
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
