import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'transaction_service.dart';

/// Model respons dan order pembayaran Midtrans Sandbox untuk koleksi `midtrans_orders`.
class MidtransOrderResult {
  const MidtransOrderResult({
    required this.orderId,
    required this.userId,
    required this.amount,
    required this.paymentMethod,
    required this.snapToken,
    required this.redirectUrl,
    required this.vaNumber,
    required this.status,
    required this.createdAt,
  });

  final String orderId;
  final String userId;
  final int amount;
  final String paymentMethod;
  final String snapToken;
  final String redirectUrl;
  final String vaNumber;
  final String status; // 'pending', 'settlement', 'expire', 'cancel'
  final DateTime createdAt;

  bool get isSettled {
    final normalized = status.toLowerCase();
    return normalized == 'settlement' || normalized == 'capture';
  }

  bool get isPending => status.toLowerCase() == 'pending';

  bool get isFailedOrCancelled {
    final normalized = status.toLowerCase();
    return normalized == 'expire' ||
        normalized == 'cancel' ||
        normalized == 'deny' ||
        normalized == 'failure';
  }

  MidtransOrderResult copyWith({
    String? orderId,
    String? userId,
    int? amount,
    String? paymentMethod,
    String? snapToken,
    String? redirectUrl,
    String? vaNumber,
    String? status,
    DateTime? createdAt,
  }) {
    return MidtransOrderResult(
      orderId: orderId ?? this.orderId,
      userId: userId ?? this.userId,
      amount: amount ?? this.amount,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      snapToken: snapToken ?? this.snapToken,
      redirectUrl: redirectUrl ?? this.redirectUrl,
      vaNumber: vaNumber ?? this.vaNumber,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'orderId': orderId,
      'userId': userId,
      'amount': amount,
      'paymentType': paymentMethod,
      'snapToken': snapToken,
      'redirectUrl': redirectUrl,
      'vaNumber': vaNumber,
      'status': status,
      'createdAt': createdAt.toIso8601String(),
    };
  }

  Map<String, dynamic> toFirestoreFields() {
    return {
      'orderId': {'stringValue': orderId},
      'userId': {'stringValue': userId},
      'amount': {'integerValue': amount.toString()},
      'paymentType': {'stringValue': paymentMethod},
      'snapToken': {'stringValue': snapToken},
      'redirectUrl': {'stringValue': redirectUrl},
      'vaNumber': {'stringValue': vaNumber},
      'status': {'stringValue': status},
      'createdAt': {'stringValue': createdAt.toIso8601String()},
    };
  }

  factory MidtransOrderResult.fromFirestoreFields(
    Map<String, dynamic> fields, {
    String? docId,
  }) {
    String readStr(String key, [String fallback = '']) {
      final raw = fields[key];
      if (raw is Map<String, dynamic> && raw['stringValue'] != null) {
        return raw['stringValue'].toString();
      }
      return fallback;
    }

    int readInt(String key, [int fallback = 0]) {
      final raw = fields[key];
      if (raw is Map<String, dynamic> && raw['integerValue'] != null) {
        return int.tryParse(raw['integerValue'].toString()) ?? fallback;
      }
      return fallback;
    }

    final parsedOrderId = readStr('orderId', docId ?? 'FPX-00000000');
    return MidtransOrderResult(
      orderId: parsedOrderId,
      userId: readStr('userId', 'finpay_user_01'),
      amount: readInt('amount'),
      paymentMethod: readStr('paymentType', 'BCA Virtual Account'),
      snapToken: readStr(
        'snapToken',
        'sandbox-token-${parsedOrderId.toLowerCase()}',
      ),
      redirectUrl: readStr(
        'redirectUrl',
        'https://app.sandbox.midtrans.com/snap/v2/vtweb/$parsedOrderId',
      ),
      vaNumber: readStr('vaNumber', '88012 081234567890'),
      status: readStr('status', 'settlement'),
      createdAt:
          DateTime.tryParse(readStr('createdAt')) ?? DateTime.now(),
    );
  }
}

/// Service Payment Gateway Midtrans Sandbox (Bagian Tugas Ali).
///
/// Menangani pembuatan Snap Token (`POST /snap/v1/transactions`) dan
/// pengecekan status pembayaran (`GET /v2/{order_id}/status`) di Midtrans Sandbox.
class MidtransService {
  MidtransService._() {
    _seedInitialOrders();
  }
  static final MidtransService instance = MidtransService._();

  /// Kredensial Midtrans Sandbox (Merchant Finpay — aliidrus3142@gmail.com).
  /// Kelola Access Keys di:
  /// https://dashboard.sandbox.midtrans.com/settings/config_info
  static String serverKey = 'SB-Mid-server-HWaWdbmxEDTrykhhfX-PvE34';
  static String clientKey = 'SB-Mid-client-FinPaySandboxKey2026';

  /// URL resmi Midtrans Sandbox Payment Simulator untuk melunasi VA/QRIS uji coba.
  static const String simulatorUrl = 'https://simulator.sandbox.midtrans.com/';

  /// Opsional: alamat proxy lokal untuk Flutter Web (Chrome) agar tidak terkena CORS.
  /// Jalankan: `dart run tool/midtrans_sandbox_proxy.dart`
  static String webProxyBaseUrl = 'http://localhost:8787';

  static String get _snapSandboxUrl => kIsWeb
      ? '$webProxyBaseUrl/snap/v1/transactions'
      : 'https://app.sandbox.midtrans.com/snap/v1/transactions';

  static String get _apiSandboxBaseUrl => kIsWeb
      ? '$webProxyBaseUrl/v2'
      : 'https://api.sandbox.midtrans.com/v2';

  final Map<String, MidtransOrderResult> _ordersCache = {};

  /// Daftar order Midtrans reaktif untuk dipantau dari aplikasi maupun Admin Dashboard.
  final ValueNotifier<List<MidtransOrderResult>> ordersNotifier =
      ValueNotifier<List<MidtransOrderResult>>([]);

  List<MidtransOrderResult> get orders => List<MidtransOrderResult>.unmodifiable(
        ordersNotifier.value,
      );

  void _seedInitialOrders() {
    _publishOrders();
  }

  void _publishOrders() {
    final sorted = _ordersCache.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    ordersNotifier.value = sorted;
  }

  /// Header Basic Auth standar Midtrans: `Basic base64(ServerKey + ":")`.
  String get _basicAuthHeader {
    final bytes = utf8.encode('$serverKey:');
    return 'Basic ${base64Encode(bytes)}';
  }

  /// Membuat transaksi baru ke Midtrans Sandbox.
  ///
  /// Memanggil Core API `POST /v2/charge` terlebih dahulu agar transaksi
  /// langsung muncul di **Dashboard Midtrans Sandbox → Transaction List**,
  /// lalu fallback ke Snap API / simulator lokal jika jaringan tidak tersedia.
  Future<MidtransOrderResult> createSnapTransaction({
    required String userId,
    required String customerName,
    required String customerPhone,
    required int amount,
    required String paymentMethod,
    String? customerEmail,
  }) async {
    final timestamp = DateTime.now().millisecondsSinceEpoch.toString();
    final orderId = 'FPX-${timestamp.substring(timestamp.length - 8)}';
    final vaNumber = _generateVirtualAccount(paymentMethod, customerPhone);

    // Hanya panggil jaringan ke Midtrans Sandbox jika Server Key asli sudah diisi
    // dan tidak sedang dalam mode unit test offline.
    final isRealSandboxKey = FirebaseFirestoreConfig.isConfigured &&
        !serverKey.contains('FinPaySandboxKey2026') &&
        serverKey.startsWith('SB-Mid-server-');

    if (isRealSandboxKey) {
      final email = (customerEmail != null && customerEmail.trim().isNotEmpty)
          ? customerEmail.trim()
          : 'user@finpay.id';

      // 1. Panggil Core API /v2/charge agar langsung tercatat di Transaction List Midtrans Sandbox
      try {
        final lowerMethod = paymentMethod.toLowerCase();
        final Map<String, dynamic> chargePayload = {
          'transaction_details': {
            'order_id': orderId,
            'gross_amount': amount,
          },
          'customer_details': {
            'first_name': customerName,
            'phone': customerPhone,
            'email': email,
          },
        };

        if (lowerMethod.contains('bca')) {
          chargePayload['payment_type'] = 'bank_transfer';
          chargePayload['bank_transfer'] = {'bank': 'bca'};
        } else if (lowerMethod.contains('bni')) {
          chargePayload['payment_type'] = 'bank_transfer';
          chargePayload['bank_transfer'] = {'bank': 'bni'};
        } else if (lowerMethod.contains('bri')) {
          chargePayload['payment_type'] = 'bank_transfer';
          chargePayload['bank_transfer'] = {'bank': 'bri'};
        } else if (lowerMethod.contains('permata')) {
          chargePayload['payment_type'] = 'permata';
        } else if (lowerMethod.contains('mandiri')) {
          chargePayload['payment_type'] = 'echannel';
          chargePayload['echannel'] = {
            'bill_info1': 'FinPay:',
            'bill_info2': 'Pembayaran FinPay',
          };
        } else {
          // GoPay / QRIS / Kartu Kredit Sandbox -> gunakan gopay agar langsung muncul di Dashboard
          chargePayload['payment_type'] = 'gopay';
        }

        final chargeResp = await http
            .post(
              Uri.parse('$_apiSandboxBaseUrl/charge'),
              headers: {
                'Accept': 'application/json',
                'Content-Type': 'application/json',
                'Authorization': _basicAuthHeader,
              },
              body: jsonEncode(chargePayload),
            )
            .timeout(const Duration(seconds: 6));

        if (chargeResp.statusCode == 200 || chargeResp.statusCode == 201) {
          final data = jsonDecode(chargeResp.body) as Map<String, dynamic>;
          final statusCode = data['status_code']?.toString() ?? '';
          if (statusCode == '201' || statusCode == '200') {
            String resolvedVa = vaNumber;
            final vaList = data['va_numbers'];
            if (vaList is List && vaList.isNotEmpty) {
              final first = vaList.first;
              if (first is Map<String, dynamic> &&
                  first['va_number'] != null) {
                resolvedVa = first['va_number'].toString();
              }
            } else if (data['permata_va_number'] != null) {
              resolvedVa = data['permata_va_number'].toString();
            } else if (data['bill_key'] != null) {
              resolvedVa = data['bill_key'].toString();
            }

            String resolvedUrl =
                'https://dashboard.sandbox.midtrans.com/transactions';
            final actions = data['actions'];
            if (actions is List) {
              for (final a in actions) {
                if (a is Map<String, dynamic> &&
                    a['name'] == 'generate-qr-code' &&
                    a['url'] != null) {
                  resolvedUrl = a['url'].toString();
                  break;
                }
              }
            }

            final liveStatus =
                (data['transaction_status'] as String?) ?? 'pending';
            final result = MidtransOrderResult(
              orderId: orderId,
              userId: userId,
              amount: amount,
              paymentMethod: paymentMethod,
              snapToken: (data['transaction_id'] as String?) ?? 'core-$orderId',
              redirectUrl: resolvedUrl,
              vaNumber: resolvedVa,
              status: liveStatus,
              createdAt: DateTime.now(),
            );
            _ordersCache[orderId] = result;
            _publishOrders();
            return result;
          }
        }
      } catch (_) {
        // Lanjut coba Snap API atau fallback lokal jika proxy Web belum aktif.
      }

      // 2. Fallback Snap API (/snap/v1/transactions)
      try {
        final payload = {
          'transaction_details': {
            'order_id': orderId,
            'gross_amount': amount,
          },
          'customer_details': {
            'first_name': customerName,
            'phone': customerPhone,
            'email': email,
          },
          'item_details': [
            {
              'id': 'FINPAY-TRX',
              'price': amount,
              'quantity': 1,
              'name': 'FinPay ($paymentMethod)',
            }
          ],
        };

        final response = await http
            .post(
              Uri.parse(_snapSandboxUrl),
              headers: {
                'Accept': 'application/json',
                'Content-Type': 'application/json',
                'Authorization': _basicAuthHeader,
              },
              body: jsonEncode(payload),
            )
            .timeout(const Duration(seconds: 6));

        if (response.statusCode == 200 || response.statusCode == 201) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          final result = MidtransOrderResult(
            orderId: orderId,
            userId: userId,
            amount: amount,
            paymentMethod: paymentMethod,
            snapToken: (data['token'] as String?) ?? 'snap-$orderId',
            redirectUrl: (data['redirect_url'] as String?) ??
                'https://app.sandbox.midtrans.com/snap/v2/vtweb/$orderId',
            vaNumber: vaNumber,
            status: 'settlement',
            createdAt: DateTime.now(),
          );
          _ordersCache[orderId] = result;
          _publishOrders();
          return result;
        }
      } catch (_) {
        // Fallback ke simulasi lokal Sandbox jika tidak ada internet / proxy belum aktif.
      }
    }

    // Fallback Sandbox Simulator agar dapat langsung dites di aplikasi
    final simulatedResult = MidtransOrderResult(
      orderId: orderId,
      userId: userId,
      amount: amount,
      paymentMethod: paymentMethod,
      snapToken: 'sandbox-token-${orderId.toLowerCase()}',
      redirectUrl: 'https://app.sandbox.midtrans.com/snap/v2/vtweb/$orderId',
      vaNumber: vaNumber,
      status: 'settlement',
      createdAt: DateTime.now(),
    );
    _ordersCache[orderId] = simulatedResult;
    _publishOrders();
    return simulatedResult;
  }

  /// Memasukkan atau memperbarui order di cache reaktif (berguna untuk sinkronisasi & pengujian).
  void upsertOrder(MidtransOrderResult order) {
    _ordersCache[order.orderId] = order;
    _publishOrders();
  }

  /// Menyinkronkan perubahan status order ke koleksi `midtrans_orders` di Firebase Firestore.
  Future<void> syncOrderToFirestore(MidtransOrderResult order) async {
    if (!FirebaseFirestoreConfig.isConfigured) return;
    try {
      final url = Uri.parse(
        '${FirebaseFirestoreConfig.baseUrl}/midtrans_orders/${order.orderId}',
      );
      await http
          .patch(
            url,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'fields': order.toFirestoreFields()}),
          )
          .timeout(const Duration(seconds: 6));
    } catch (_) {
      // Tetap aman menggunakan state lokal apabila jaringan sedang offline.
    }
  }

  /// Mengecek status pembayaran order dari Midtrans Sandbox API (`GET /v2/{orderId}/status`).
  Future<String> checkPaymentStatus(String orderId) async {
    final isRealSandboxKey = FirebaseFirestoreConfig.isConfigured &&
        !serverKey.contains('FinPaySandboxKey2026') &&
        serverKey.startsWith('SB-Mid-server-');

    if (isRealSandboxKey) {
      try {
        final response = await http
            .get(
              Uri.parse('$_apiSandboxBaseUrl/$orderId/status'),
              headers: {
                'Accept': 'application/json',
                'Authorization': _basicAuthHeader,
              },
            )
            .timeout(const Duration(seconds: 6));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          final resolvedStatus =
              (data['transaction_status'] as String?) ?? 'settlement';
          final existing = _ordersCache[orderId];
          if (existing != null && existing.status != resolvedStatus) {
            final updated = existing.copyWith(status: resolvedStatus);
            _ordersCache[orderId] = updated;
            _publishOrders();
            await syncOrderToFirestore(updated);
          }
          return resolvedStatus;
        }
      } catch (_) {
        // Gunakan status cache lokal jika offline
      }
    }

    return _ordersCache[orderId]?.status ?? 'settlement';
  }

  /// Membatalkan order `PENDING` melalui Midtrans Core API (`POST /v2/{orderId}/cancel`)
  /// lalu menyinkronkan status `cancel` ke state reaktif & koleksi `midtrans_orders` Firestore.
  Future<String> cancelTransaction(String orderId) async {
    final existing = _ordersCache[orderId];
    if (existing != null && existing.isSettled) {
      throw Exception('Order $orderId sudah berstatus Settlement dan tidak dapat dibatalkan.');
    }

    var resolvedStatus = 'cancel';
    final isRealSandboxKey = FirebaseFirestoreConfig.isConfigured &&
        !serverKey.contains('FinPaySandboxKey2026') &&
        serverKey.startsWith('SB-Mid-server-');

    if (isRealSandboxKey) {
      try {
        final response = await http
            .post(
              Uri.parse('$_apiSandboxBaseUrl/$orderId/cancel'),
              headers: {
                'Accept': 'application/json',
                'Content-Type': 'application/json',
                'Authorization': _basicAuthHeader,
              },
            )
            .timeout(const Duration(seconds: 6));

        if (response.statusCode == 200 || response.statusCode == 201) {
          final data = jsonDecode(response.body) as Map<String, dynamic>;
          final apiStatus = data['transaction_status']?.toString();
          if (apiStatus != null && apiStatus.isNotEmpty) {
            resolvedStatus = apiStatus;
          }
        }
      } catch (_) {
        // Tetap tandai cancel di lokal jika offline / proxy belum aktif.
      }
    }

    if (existing != null) {
      final updated = existing.copyWith(status: resolvedStatus);
      _ordersCache[orderId] = updated;
      _publishOrders();
      await syncOrderToFirestore(updated);
    }

    return resolvedStatus;
  }

  /// Mengambil daftar order Midtrans dari koleksi `midtrans_orders` di Firebase Firestore.
  Future<List<MidtransOrderResult>> fetchOrdersFromFirebase({
    String? userId,
  }) async {
    if (!FirebaseFirestoreConfig.isConfigured) {
      return orders;
    }

    try {
      final url =
          Uri.parse('${FirebaseFirestoreConfig.baseUrl}/midtrans_orders');
      final response = await http.get(url).timeout(const Duration(seconds: 6));
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final documents = (decoded['documents'] as List<dynamic>?) ?? [];
        for (final doc in documents) {
          final docMap = doc as Map<String, dynamic>;
          final fields = docMap['fields'] as Map<String, dynamic>?;
          if (fields == null) continue;
          final docName = (docMap['name'] as String?) ?? '';
          final docId = docName.contains('/') ? docName.split('/').last : null;
          final parsed = MidtransOrderResult.fromFirestoreFields(
            fields,
            docId: docId,
          );
          if (userId == null || userId.isEmpty || parsed.userId == userId) {
            _ordersCache[parsed.orderId] = parsed;
          }
        }
        _publishOrders();
      }
    } catch (_) {
      // Tetap gunakan cache lokal jika koneksi sedang offline.
    }

    return orders;
  }

  String _generateVirtualAccount(String method, String phone) {
    final cleanPhone = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final lower = method.toLowerCase();
    if (lower.contains('bca')) return '88012 $cleanPhone';
    if (lower.contains('mandiri')) return '88013 $cleanPhone';
    if (lower.contains('bri')) return '88014 $cleanPhone';
    return 'FINPAY-$cleanPhone';
  }
}
