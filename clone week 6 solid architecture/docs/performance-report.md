# Performance Optimization Report

Laporan optimasi performa aplikasi Flutter **Auth API & FCM Kampus (Clean Architecture)** berdasarkan modul Minggu 11 (*Performance Optimization*).

---

## 1. Baseline & Temuan Awal (Code & Architecture Audit)

Sebelum optimasi, ditemukan beberapa bottleneck potensial pada UI Thread, Raster Thread, dan Jaringan:

1. **Over-rebuild di `HomePage` dan `LoginPage`**:
   - `HomePage.build()` memanggil `ref.watch(fcmTokenProvider)`, `ref.watch(notificationListProvider)`, dan `ref.watch(tokenInfoProvider)` langsung di root `build()`, sehingga perubahan pada 1 item notifikasi memicu rebuild seluruh halaman (termasuk kartu profil, kartu keamanan token, dan kartu FCM).
   - `LoginPage.build()` memanggil `ref.watch(authStateProvider)` secara utuh padahal hanya membutuhkan `isLoading`.
2. **`ListView.separated(shrinkWrap: true)` pada Daftar Notifikasi**:
   - Penggunaan `shrinkWrap: true` di dalam `ListView` utama memaksa Flutter menghitung layout seluruh item notifikasi sekaligus, menghilangkan manfaat lazy loading.
3. **Belum Ada Isolasi Paint (`RepaintBoundary`)**:
   - Item `Dismissible` notifikasi yang digeser berbagi layer paint dengan daftar dan kartu di sekitarnya.
4. **Belum Ada Retry, Kompresi Header, dan Cache Profil pada Data Layer**:
   - `buildApiClient()` belum menyertakan `Accept-Encoding: gzip, deflate` maupun retry interceptor untuk kegagalan jaringan sementara pada request idempotent (`GET`).
   - `AuthRepositoryImpl.fetchProfile()` selalu menembak endpoint remote meskipun data profil baru saja diambil.
5. **Batas Memcache Gambar Global Belum Diatur**:
   - `PaintingBinding.instance.imageCache` masih menggunakan batas default tanpa pembatasan memori eksplisit.

### Tabel Profiling DevTools (`flutter run --profile`)
> Jalankan `flutter run --profile` pada perangkat/emulator, rekam skenario (login, scroll dashboard, tambah/hapus notifikasi, uji `GetProfileUseCase`), lalu simpan screenshot Flame Chart di `screenshots/before-profile.png` dan `screenshots/after-profile.png`.

| Metrik | Baseline (Before) | Target | After Optimization |
| :--- | :---: | :---: | :---: |
| Rata-rata Frame Time (UI/Raster) | *(Isi dari DevTools)* | `< 16.67 ms` (60 FPS) | *(Isi dari DevTools)* |
| Jumlah Jank Frame (Merah/Kuning) | *(Isi dari DevTools)* | `0` / minimal | *(Isi dari DevTools)* |
| Heap Memory Usage | *(Isi dari DevTools)* | Stabil, tanpa leak | *(Isi dari DevTools)* |

---

## 2. Optimasi yang Diterapkan & Alasan Pemilihan

1. **Ekstraksi Widget + `const` Constructor + Riverpod `select()`**
   - **File**: `lib/presentation/pages/home_page.dart`, `lib/presentation/pages/login_page.dart`
   - **Implementasi**: Memecah `HomePage` menjadi `_NotificationBadgeButton`, `_UserProfileCard`, `_NotificationSection`, `_NotificationTile`, `_TokenSecurityCard`, dan `_FcmTokenCard`. Menggunakan `ref.watch(notificationListProvider.select((list) => list.length))` pada badge notifikasi dan `ref.watch(authStateProvider.select((s) => s.isLoading))` pada halaman login.
   - **Alasan**: Membatasi cakupan rebuild hanya pada widget yang benar-benar bergantung pada potongan state yang berubah.

2. **Lazy Rendering List & `RepaintBoundary`**
   - **File**: `lib/presentation/pages/home_page.dart`
   - **Implementasi**: Menghapus `shrinkWrap: true` + `NeverScrollableScrollPhysics()` dan membungkus `ListView.separated` dengan `ConstrainedBox(maxHeight: 340)` agar item dibangun secara lazy sesuai viewport. Setiap `_NotificationTile` dibungkus `RepaintBoundary`.
   - **Alasan**: Menghindari layout pass `O(N)` di dalam scroll view bersarang serta mengisolasi animasi geser `Dismissible`.

3. **Kompresi Header, `RetryInterceptor`, & Cache-First Profile**
   - **File**: `lib/data/network/retry_interceptor.dart`, `lib/data/network/api_client.dart`, `lib/data/repositories/auth_repository_impl.dart`
   - **Implementasi**: Menambahkan header `'Accept-Encoding': 'gzip, deflate'` dan `RetryInterceptor` (maks 2 retry dengan jeda `600ms`, `1200ms` untuk request idempotent `GET` pada timeout/error jaringan). Menambahkan in-memory cache (TTL 60 detik) pada `AuthRepositoryImpl.fetchProfile()` yang dibersihkan saat `login()`/`logout()`.
   - **Alasan**: Mengurangi ukuran payload, meningkatkan ketahanan koneksi, dan mencegah request profil berulang.

4. **Pembatasan Memcache Gambar (`imageCache`)**
   - **File**: `lib/main.dart`
   - **Implementasi**: Mengatur `PaintingBinding.instance.imageCache.maximumSize = 100` dan `maximumSizeBytes = 50 << 20` (50 MB).
   - **Alasan**: Mencegah lonjakan penggunaan memori gambar pada perangkat berspesifikasi rendah.

---

## 3. Hasil Verifikasi Teknis

- `flutter analyze`: **0 error** (hanya `info` lint bawaan proyek).
- `flutter test`: **4/4 unit & widget test lulus** (`All tests passed!`).

---

## 4. Refleksi

1. **Optimasi mana yang memberikan dampak terbesar dan mengapa?**
   Ekstraksi widget dan penggunaan Riverpod `select()` pada `HomePage` memberikan dampak terbesar karena sebelumnya setiap perubahan pada daftar notifikasi memicu rebuild seluruh pohon widget halaman utama.
2. **Bagaimana memverifikasi bahwa optimasi benar-benar bekerja (bukan placebo)?**
   Dengan mengukur frame time, jumlah frame kuning/merah pada Flame Chart & Frame Chart di Flutter DevTools (`flutter run --profile`), memantau jumlah `build` yang terpanggil per interaksi, serta membandingkan Heap Snapshot sebelum dan sesudah navigasi/interaksi berulang.
3. **Trade-off apa yang dihadapi (misalnya kompleksitas kode vs performa)?**
   Memecah satu halaman besar menjadi banyak widget kecil (`_UserProfileCard`, `_NotificationSection`, `_NotificationTile`, dll.) dan menambahkan cache TTL di repository menambah jumlah kelas dan state cache yang perlu di-invalidate saat `login()`/`logout()`. Namun, kode menjadi lebih modular dan mudah diuji.
4. **Kapan sebaiknya optimasi premature dihindari?**
   Optimasi yang memperumit arsitektur (seperti caching kompleks atau isolasi manual berlebihan) sebaiknya dihindari sebelum fitur berjalan benar dan sebelum profiling di mode `--profile` membuktikan adanya bottleneck nyata. Praktik dasar yang bersih seperti `const` constructor, `select()`, dan `dispose()` tetap aman diterapkan sejak awal.
