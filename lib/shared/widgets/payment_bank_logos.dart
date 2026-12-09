import 'package:flutter/material.dart';

/// Jenis logo bank Indonesia untuk tampilan pembayaran bergaya Midtrans Snap.
enum PaymentBankBrand { bca, mandiri, bni, bri, permata }

/// Widget logo vektor bank (BCA, Mandiri, BNI, BRI, Permata) bergaya Midtrans Snap
/// — tajam di semua resolusi dan 100% offline-safe tanpa bergantung aset eksternal.
class PaymentBankLogo extends StatelessWidget {
  const PaymentBankLogo({
    super.key,
    required this.brand,
    this.compact = false,
  });

  factory PaymentBankLogo.fromCode(
    String bankCode, {
    Key? key,
    bool compact = false,
  }) {
    final lower = bankCode.toLowerCase();
    final brand = lower.contains('mandiri')
        ? PaymentBankBrand.mandiri
        : lower.contains('bni')
            ? PaymentBankBrand.bni
            : lower.contains('bri')
                ? PaymentBankBrand.bri
                : lower.contains('permata')
                    ? PaymentBankBrand.permata
                    : PaymentBankBrand.bca;
    return PaymentBankLogo(key: key, brand: brand, compact: compact);
  }

  final PaymentBankBrand brand;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final height = compact ? 22.0 : 26.0;
    final horizontalPadding = compact ? 6.0 : 8.0;

    return Container(
      height: height,
      padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: switch (brand) {
          PaymentBankBrand.bca => _buildBca(),
          PaymentBankBrand.mandiri => _buildMandiri(),
          PaymentBankBrand.bni => _buildBni(),
          PaymentBankBrand.bri => _buildBri(),
          PaymentBankBrand.permata => _buildPermata(),
        },
      ),
    );
  }

  List<Widget> _buildBca() {
    return [
      Container(
        width: compact ? 10 : 12,
        height: compact ? 10 : 12,
        decoration: BoxDecoration(
          color: const Color(0xFF00529C).withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.local_florist_rounded,
          size: compact ? 8 : 9,
          color: const Color(0xFF00529C),
        ),
      ),
      const SizedBox(width: 3),
      Text(
        'BCA',
        style: TextStyle(
          color: const Color(0xFF00529C),
          fontWeight: FontWeight.w900,
          fontStyle: FontStyle.italic,
          fontSize: compact ? 10 : 11,
          letterSpacing: 0.3,
        ),
      ),
    ];
  }

  List<Widget> _buildMandiri() {
    return [
      Stack(
        clipBehavior: Clip.none,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              'mandiri',
              style: TextStyle(
                color: const Color(0xFF003D79),
                fontWeight: FontWeight.w800,
                fontSize: compact ? 9.5 : 10.5,
                letterSpacing: -0.2,
              ),
            ),
          ),
          Positioned(
            top: 0,
            right: 0,
            child: Container(
              width: compact ? 14 : 16,
              height: 2.5,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFF5A623), Color(0xFFFACC15)],
                ),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      ),
    ];
  }

  List<Widget> _buildBni() {
    return [
      Container(
        width: compact ? 8 : 9,
        height: compact ? 8 : 9,
        decoration: const BoxDecoration(
          color: Color(0xFFF15A23),
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(4),
            bottomRight: Radius.circular(4),
          ),
        ),
      ),
      const SizedBox(width: 3),
      Text(
        'BNI',
        style: TextStyle(
          color: const Color(0xFF005E6A),
          fontWeight: FontWeight.w900,
          fontSize: compact ? 10 : 11,
          letterSpacing: 0.4,
        ),
      ),
    ];
  }

  List<Widget> _buildBri() {
    return [
      Container(
        width: compact ? 11 : 12,
        height: compact ? 11 : 12,
        decoration: BoxDecoration(
          color: const Color(0xFF00529C),
          borderRadius: BorderRadius.circular(2.5),
        ),
        alignment: Alignment.center,
        child: Text(
          'B',
          style: TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: compact ? 7.5 : 8.5,
            height: 1,
          ),
        ),
      ),
      const SizedBox(width: 3),
      Text(
        'BANK BRI',
        style: TextStyle(
          color: const Color(0xFF00529C),
          fontWeight: FontWeight.w800,
          fontSize: compact ? 8.5 : 9.5,
          letterSpacing: 0.1,
        ),
      ),
    ];
  }

  List<Widget> _buildPermata() {
    return [
      Text(
        'Permata',
        style: TextStyle(
          color: const Color(0xFF15803D),
          fontWeight: FontWeight.w800,
          fontSize: compact ? 9 : 10,
          letterSpacing: -0.2,
        ),
      ),
      const SizedBox(width: 2),
      Transform.rotate(
        angle: 0.78,
        child: Container(
          width: compact ? 6 : 7,
          height: compact ? 6 : 7,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF84CC16), Color(0xFFF59E0B)],
            ),
            borderRadius: BorderRadius.all(Radius.circular(1.5)),
          ),
        ),
      ),
    ];
  }
}
