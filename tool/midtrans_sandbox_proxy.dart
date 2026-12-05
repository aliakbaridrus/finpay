// ignore_for_file: avoid_print
import 'dart:convert';
import 'dart:io';

/// Proxy CORS ringan untuk menghubungkan FinPay (Flutter Web / Chrome)
/// ke Midtrans Sandbox API (`app.sandbox.midtrans.com` & `api.sandbox.midtrans.com`).
///
/// Server Key Midtrans dibaca secara aman dari file lokal `.env` (diabaikan oleh Git)
/// atau environment variable `MIDTRANS_SERVER_KEY`, sehingga tidak pernah tertulis
/// di dalam kode frontend maupun repository GitHub.
///
/// Cara menjalankan:
/// 1. Salin `.env.example` menjadi `.env` lalu isi `MIDTRANS_SERVER_KEY=...`
/// 2. Jalankan: `dart run tool/midtrans_sandbox_proxy.dart`
Future<void> main(List<String> args) async {
  final env = _loadEnvMap();
  final envPort = int.tryParse(env['MIDTRANS_PROXY_PORT'] ?? '');
  final port =
      args.isNotEmpty ? (int.tryParse(args.first) ?? envPort ?? 8787) : (envPort ?? 8787);
  final envServerKey = env['MIDTRANS_SERVER_KEY'] ?? '';

  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  print(
    '[FinPay Midtrans Proxy] Aktif di http://localhost:$port -> Midtrans Sandbox API',
  );
  if (envServerKey.isNotEmpty) {
    print(
      '[FinPay Midtrans Proxy] MIDTRANS_SERVER_KEY berhasil dimuat dari .env / environment.',
    );
  } else {
    print(
      '[FinPay Midtrans Proxy] PERINGATAN: MIDTRANS_SERVER_KEY belum diatur. '
      'Buat file `.env` dari `.env.example` lalu isi MIDTRANS_SERVER_KEY.',
    );
  }

  final httpClient = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10);

  await for (final request in server) {
    _applyCorsHeaders(request.response);

    if (request.method == 'OPTIONS') {
      request.response.statusCode = HttpStatus.noContent;
      await request.response.close();
      continue;
    }

    try {
      final path = request.uri.path;
      late final Uri targetUri;
      if (path.startsWith('/snap/')) {
        targetUri = Uri.parse('https://app.sandbox.midtrans.com$path');
      } else if (path.startsWith('/v2/')) {
        targetUri = Uri.parse('https://api.sandbox.midtrans.com$path');
      } else {
        request.response.statusCode = HttpStatus.ok;
        request.response.headers.contentType = ContentType.json;
        request.response.write(
          jsonEncode({
            'status': 'ok',
            'service': 'FinPay Midtrans Sandbox CORS Proxy',
            'hasServerKey': envServerKey.isNotEmpty,
          }),
        );
        await request.response.close();
        continue;
      }

      final outbound = await httpClient.openUrl(request.method, targetUri);
      final incomingAuth =
          request.headers.value(HttpHeaders.authorizationHeader);
      if (incomingAuth != null && incomingAuth.isNotEmpty) {
        outbound.headers.set(HttpHeaders.authorizationHeader, incomingAuth);
      } else if (envServerKey.isNotEmpty) {
        final encoded = base64Encode(utf8.encode('$envServerKey:'));
        outbound.headers.set(
          HttpHeaders.authorizationHeader,
          'Basic $encoded',
        );
      }
      outbound.headers.set(HttpHeaders.acceptHeader, 'application/json');
      outbound.headers.set(HttpHeaders.contentTypeHeader, 'application/json');

      if (request.method == 'POST' || request.method == 'PUT') {
        final bodyBytes = await request.fold<List<int>>(
          <int>[],
          (prev, chunk) => prev..addAll(chunk),
        );
        outbound.add(bodyBytes);
      }

      final upstream = await outbound.close();
      final responseBody = await utf8.decoder.bind(upstream).join();

      request.response.statusCode = upstream.statusCode;
      request.response.headers.contentType = ContentType.json;
      request.response.write(responseBody);
      await request.response.close();

      print(
        '[FinPay Midtrans Proxy] ${request.method} $path -> ${upstream.statusCode}',
      );
    } catch (e) {
      request.response.statusCode = HttpStatus.badGateway;
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'error': e.toString()}));
      await request.response.close();
    }
  }
}

Map<String, String> _loadEnvMap() {
  final values = <String, String>{};

  for (final fileName in const ['.env', '.env.midtrans']) {
    final file = File(fileName);
    if (!file.existsSync()) continue;
    for (final rawLine in file.readAsLinesSync()) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final eqIndex = line.indexOf('=');
      if (eqIndex <= 0) continue;
      final key = line.substring(0, eqIndex).trim();
      var value = line.substring(eqIndex + 1).trim();
      if ((value.startsWith('"') && value.endsWith('"')) ||
          (value.startsWith("'") && value.endsWith("'"))) {
        value = value.substring(1, value.length - 1).trim();
      }
      if (key.isNotEmpty && value.isNotEmpty) {
        values[key] = value;
      }
    }
  }

  for (final key in const ['MIDTRANS_SERVER_KEY', 'MIDTRANS_PROXY_PORT']) {
    final fromSystem = Platform.environment[key]?.trim() ?? '';
    if (fromSystem.isNotEmpty) {
      values[key] = fromSystem;
    }
  }

  return values;
}

void _applyCorsHeaders(HttpResponse response) {
  response.headers.set('Access-Control-Allow-Origin', '*');
  response.headers.set(
    'Access-Control-Allow-Methods',
    'GET, POST, PUT, OPTIONS',
  );
  response.headers.set(
    'Access-Control-Allow-Headers',
    'Origin, Content-Type, Accept, Authorization',
  );
}
