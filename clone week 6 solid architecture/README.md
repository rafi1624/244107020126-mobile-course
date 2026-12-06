# Auth API & FCM Kampus (Clean Architecture + Performance Optimization)

Aplikasi Flutter berbasis Clean Architecture (Domain, Data, Presentation), Riverpod, GoRouter, Dio, Flutter Secure Storage, dan Firebase Cloud Messaging (FCM) yang telah dioptimasi performanya sesuai modul **Minggu 11: Performance Optimization**.

## Optimasi Performa yang Diterapkan

1. **Pengurangan Widget Rebuild**:
   - Ekstraksi section pada `HomePage` (`_NotificationBadgeButton`, `_UserProfileCard`, `_NotificationSection`, `_NotificationTile`, `_TokenSecurityCard`, `_FcmTokenCard`).
   - Penggunaan `ref.watch(...select(...))` pada `HomePage` dan `LoginPage` serta `const` constructor.
2. **Lazy Loading & Isolasi Paint**:
   - Mengganti `ListView.separated(shrinkWrap: true)` menjadi `ConstrainedBox` + `ListView.separated` lazy-rendered.
   - Membungkus item notifikasi `Dismissible` dengan `RepaintBoundary`.
3. **Optimasi Jaringan & Caching**:
   - Menambahkan header `Accept-Encoding: gzip, deflate` dan `RetryInterceptor` pada `Dio` (`lib/data/network/retry_interceptor.dart`).
   - Menambahkan in-memory profile cache (Cache-First, TTL 60 detik) pada `AuthRepositoryImpl`.
4. **Manajemen Memori**:
   - Pembatasan `PaintingBinding.instance.imageCache` (`100` item / `50 MB`) di `lib/main.dart`.

Detail lengkap analisis, laporan, dan refleksi tersedia di [docs/performance-report.md](docs/performance-report.md).

## Verifikasi Kualitas Kode

```bash
flutter analyze
# 0 errors (hanya info lint bawaan)

flutter test
# 00:01 +4: All tests passed!
```
