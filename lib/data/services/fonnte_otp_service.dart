import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../../features/auth/auth_config.dart';

/// Hasil pengiriman OTP WhatsApp via Fonnte API.
class FonnteOtpSendResult {
  const FonnteOtpSendResult({
    required this.sentViaFonnte,
    this.errorMessage,
  });

  /// `true` jika pesan OTP benar-benar terkirim melalui server Fonnte.
  final bool sentViaFonnte;

  /// Pesan kendala (jika token belum diatur, jaringan/CORS bermasalah, atau ditolak Fonnte).
  final String? errorMessage;
}

class _OtpEntry {
  const _OtpEntry({
    required this.code,
    required this.expiresAt,
    required this.sentViaFonnte,
  });

  final String code;
  final DateTime expiresAt;
  final bool sentViaFonnte;
}

/// Service pengiriman & verifikasi OTP WhatsApp 4 digit menggunakan Fonnte API.
///
/// Endpoint resmi Fonnte: `POST https://api.fonnte.com/send`
/// Header: `Authorization: <FONNTE_DEVICE_TOKEN>`
///
/// Cara menyetel token:
/// 1. Lewat CLI (direkomendasikan agar token tidak ikut ter-commit):
///    `flutter run -d chrome --dart-define=FONNTE_TOKEN=TOKEN_DEVICE_FONNTE_KAMU`
/// 2. Atau isi langsung `apiToken` di bawah untuk testing lokal.
class FonnteOtpService {
  FonnteOtpService._();
  static final FonnteOtpService instance = FonnteOtpService._();

  static const String _fonnteEndpoint = 'https://api.fonnte.com/send';
  static const Duration _otpTtl = Duration(minutes: 3);

  /// Token Device dari dashboard Fonnte (`md.fonnte.com` -> Device -> Token).
  static String apiToken = const String.fromEnvironment(
    'FONNTE_TOKEN',
    defaultValue: '',
  );

  static bool get isConfigured => apiToken.trim().isNotEmpty;

  final Map<String, _OtpEntry> _activeOtps = <String, _OtpEntry>{};
  final Random _random = Random.secure();

  /// Normalisasi nomor HP menjadi format `628xxxxxxxxxx` untuk Fonnte.
  String _normalizeTo62(String rawPhone) {
    var digits = rawPhone.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('0')) {
      digits = '62${digits.substring(1)}';
    } else if (!digits.startsWith('62')) {
      digits = '62$digits';
    }
    return digits;
  }

  String _generateFourDigitOtp() {
    final number = 1000 + _random.nextInt(9000);
    return number.toString();
  }

  /// Membuat kode OTP 4 digit acak dan mengirimkannya ke WhatsApp tujuan via Fonnte.
  Future<FonnteOtpSendResult> sendOtp({
    required String phone,
    required String purposeLabel,
  }) async {
    final target62 = _normalizeTo62(phone);
    if (target62.length < 10) {
      return const FonnteOtpSendResult(
        sentViaFonnte: false,
        errorMessage: 'Format nomor WhatsApp tidak valid.',
      );
    }

    final code = _generateFourDigitOtp();
    final expiresAt = DateTime.now().add(_otpTtl);

    if (!isConfigured) {
      _activeOtps[target62] = _OtpEntry(
        code: AuthConfig.demoOtp,
        expiresAt: expiresAt,
        sentViaFonnte: false,
      );
      return const FonnteOtpSendResult(
        sentViaFonnte: false,
        errorMessage:
            'Token Fonnte belum diatur. Jalankan dengan --dart-define=FONNTE_TOKEN=... (Mode demo aktif: OTP ${AuthConfig.demoOtp}).',
      );
    }

    final message = '*FinPay — Kode Verifikasi OTP*\n\n'
        'Kode OTP untuk *$purposeLabel* kamu adalah: *$code*\n\n'
        'Kode berlaku selama 3 menit. Jangan bagikan kode ini kepada siapa pun, termasuk pihak yang mengaku dari FinPay.';

    try {
      final response = await http
          .post(
            Uri.parse(_fonnteEndpoint),
            headers: <String, String>{
              'Authorization': apiToken.trim(),
            },
            body: <String, String>{
              'target': target62,
              'message': message,
              'countryCode': '62',
            },
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic> && decoded['status'] == true) {
          _activeOtps[target62] = _OtpEntry(
            code: code,
            expiresAt: expiresAt,
            sentViaFonnte: true,
          );
          return const FonnteOtpSendResult(sentViaFonnte: true);
        }
        final reason = (decoded is Map<String, dynamic>)
            ? (decoded['reason']?.toString() ?? 'Gagal mengirim pesan WhatsApp.')
            : 'Respon Fonnte tidak valid.';
        _activeOtps[target62] = _OtpEntry(
          code: AuthConfig.demoOtp,
          expiresAt: expiresAt,
          sentViaFonnte: false,
        );
        return FonnteOtpSendResult(
          sentViaFonnte: false,
          errorMessage: 'Fonnte: $reason',
        );
      }

      _activeOtps[target62] = _OtpEntry(
        code: AuthConfig.demoOtp,
        expiresAt: expiresAt,
        sentViaFonnte: false,
      );
      return FonnteOtpSendResult(
        sentViaFonnte: false,
        errorMessage:
            'Gagal menghubungi Fonnte (HTTP ${response.statusCode}).',
      );
    } catch (_) {
      // Fallback aman apabila offline atau terkena CORS di browser Web.
      _activeOtps[target62] = _OtpEntry(
        code: AuthConfig.demoOtp,
        expiresAt: expiresAt,
        sentViaFonnte: false,
      );
      return const FonnteOtpSendResult(
        sentViaFonnte: false,
        errorMessage:
            'Tidak dapat menjangkau API Fonnte (cek internet / CORS Web). Fallback OTP demo aktif.',
      );
    }
  }

  /// Memverifikasi kode OTP 4 digit yang dimasukkan pengguna.
  ({bool valid, String? error}) verifyOtp({
    required String phone,
    required String inputCode,
  }) {
    final target62 = _normalizeTo62(phone);
    final entry = _activeOtps[target62];
    final cleanInput = inputCode.trim();

    if (entry == null) {
      if (!isConfigured && cleanInput == AuthConfig.demoOtp) {
        return (valid: true, error: null);
      }
      return (
        valid: false,
        error: 'Kode OTP belum dikirim. Silakan tekan Kirim ulang kode.',
      );
    }

    if (DateTime.now().isAfter(entry.expiresAt)) {
      _activeOtps.remove(target62);
      return (
        valid: false,
        error: 'Kode OTP sudah kedaluwarsa. Silakan minta kode baru.',
      );
    }

    if (cleanInput == entry.code) {
      _activeOtps.remove(target62);
      return (valid: true, error: null);
    }

    return (valid: false, error: null);
  }
}
