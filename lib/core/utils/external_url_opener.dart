import 'external_url_opener_stub.dart'
    if (dart.library.html) 'external_url_opener_web.dart' as opener;

/// Membuka URL eksternal (misal Midtrans Payment Simulator) di tab baru browser.
/// Mengembalikan `true` jika browser berhasil membuka tab baru, atau `false`
/// pada platform non-web agar UI dapat menyalin tautan sebagai fallback.
Future<bool> openExternalUrl(String url) => opener.openExternalUrlImpl(url);
