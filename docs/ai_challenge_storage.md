# AI Challenge: Analisis & Perbandingan Local Storage untuk Aplikasi Offline Notes

Dokumen ini menganalisis empat solusi penyimpanan lokal pada Flutter—**SharedPreferences**, **Hive**, **sqflite**, dan **Drift**—untuk kebutuhan aplikasi **Offline Notes** (CRUD catatan dengan antrean sinkronisasi `dirty` + penyimpanan preferensi tema `dark_mode`).

---

## 1. Perbandingan Lengkap Berdasarkan 6 Kriteria

| Kriteria | SharedPreferences | Hive | sqflite | Drift |
| :--- | :--- | :--- | :--- | :--- |
| **Query** | Tidak ada query terstruktur; hanya `get`/`set` berdasarkan key string. Filtering atau sorting harus memuat seluruh data ke memori. | Key-value / box; mendukung filter di memori (`values.where(...)`), namun tidak memiliki query engine SQL atau indexing multi-kolom bawaan. | Mendukung SQL penuh (`SELECT`, `WHERE`, `ORDER BY`, `LIMIT/OFFSET`, `COUNT`, `JOIN`, agregasi, dan FTS). | Mendukung SQL penuh dan query builder type-safe di Dart (`select`, `where`, `orderBy`, `join`, custom SQL). |
| **Relasi** | Tidak mendukung relasi antar data. | Tidak mendukung relasi secara native (hanya `HiveList` referensi objek, bukan foreign key relasional dengan cascade). | Mendukung relasi penuh (`FOREIGN KEY`, `ON DELETE CASCADE`, `JOIN`) di level SQLite. | Mendukung relasi penuh (`references`, `JOIN`, nested results) dengan validasi compile-time. |
| **Reaktivitas (Stream)** | Tidak ada stream perubahan data bawaan. | Mendukung `box.watch()` untuk memantau perubahan pada box atau key tertentu. | Tidak memiliki stream reaktif bawaan; perlu wrapper manual (mis. Riverpod `AsyncNotifier` / `StreamController`). | Mendukung reactive stream query bawaan (`.watch()`, `.watchSingle()`) yang otomatis emit saat tabel berubah. |
| **Type-Safety** | Rendah; terbatas pada tipe primitif (`bool`, `int`, `double`, `String`, `List<String>`). Koleksi objek harus di-encode manual ke JSON string. | Menengah; membutuhkan `TypeAdapter` (manual atau via `hive_generator` / `build_runner`) untuk objek custom. | Rendah-Menengah; hasil query berupa `List<Map<String, Object?>>`, sehingga mapping ke model Dart dan raw SQL rentan typo hingga runtime. | Tinggi; skema tabel dan query diverifikasi pada compile-time melalui code generation (`drift_dev`). |
| **Boilerplate** | Sangat minimal (cukup `SharedPreferences.getInstance()`). | Sedang; perlu inisialisasi box, registrasi adapter, dan anotasi `@HiveType` / `@HiveField` jika memakai generator. | Sedang; perlu menulis DDL `CREATE TABLE`, helper singleton `DatabaseHelper`, serta `toMap()`/`fromMap()` di model. | Tinggi di awal; membutuhkan `build_runner`, `drift_dev`, definisi `Table` class, dan file `.g.dart`. |
| **Testing** | Mudah; tersedia `SharedPreferences.setMockInitialValues({...})` bawaan untuk unit test. | Cukup mudah dengan direktori sementara (`Hive.init(tempDir)`), tetapi tetap menyentuh I/O file atau perlu mock `Box`. | Perlu abstraksi Repository + Fake Repository untuk unit test murni, atau `sqflite_common_ffi` untuk integration test SQLite in-memory. | Sangat baik; mendukung in-memory database (`NativeDatabase.memory()`) secara resmi untuk unit/integration test cepat. |

---

## 2. Rekomendasi Final (Tabel Ringkas)

| Kebutuhan Data | Pilihan Storage | Alasan Singkat |
| :--- | :--- | :--- |
| **Preferensi Aplikasi** (`dark_mode`, `last_opened_at`) | **SharedPreferences** | Data key-value primitif berukuran kecil, akses cepat, nol skema, dan ideal untuk konfigurasi UI. |
| **Koleksi Catatan & Sync Queue** (`notes`, `cached_posts`) | **sqflite** *(implementasi saat ini)* / **Drift** *(opsi scale-up)* | Mendukung query SQL terindeks (`WHERE dirty = 1`, `ORDER BY updated_at DESC`) untuk ribuan baris tanpa memuat seluruh data ke RAM. Untuk skala project saat ini `sqflite` sudah cukup ringan tanpa `build_runner`; jika kelak butuh stream query reaktif & relasi kompleks, migrasi ke `Drift` sangat direkomendasikan. |

---

## 3. Rancangan Skema Database untuk Skala 1000+ Catatan

Untuk menangani **1000+ catatan** secara responsif (sorting cepat, pencarian efisien, dan deteksi antrean sinkronisasi tanpa *full table scan*), skema SQLite dirancang dengan kolom `dirty` dan `updated_at` serta indeks terarah:

```sql
CREATE TABLE notes (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  title TEXT NOT NULL,
  body TEXT NOT NULL DEFAULT '',
  updated_at TEXT NOT NULL,          -- Format ISO-8601 UTC (sortable secara leksikografis)
  dirty INTEGER NOT NULL DEFAULT 1   -- 1 = belum tersinkron, 0 = sudah tersinkron
);

-- 1. Indeks untuk daftar utama yang selalu diurutkan dari catatan terbaru
CREATE INDEX idx_notes_updated_at
ON notes (updated_at DESC);

-- 2. Partial index khusus antrean sinkronisasi (hanya mengindeks baris dirty = 1)
-- Sangat hemat ruang dan membuat COUNT(*) / SELECT antrean sync tetap O(log N)
CREATE INDEX idx_notes_dirty_sync_queue
ON notes (updated_at ASC)
WHERE dirty = 1;

-- 3. Indeks untuk pencarian prefix/exact berdasarkan judul
CREATE INDEX idx_notes_title
ON notes (title);

-- Tabel cache respons API (dipisahkan dari tabel notes)
CREATE TABLE cached_posts (
  id INTEGER PRIMARY KEY,
  payload TEXT NOT NULL,
  cached_at TEXT NOT NULL
);
```

### Pertimbangan Performa pada Skala 1000+ Baris
1. **Pagination (`LIMIT` & `OFFSET` / Keyset):** Dengan `idx_notes_updated_at`, query halaman `SELECT * FROM notes ORDER BY updated_at DESC LIMIT 20` tidak perlu mengurutkan ulang seluruh tabel.
2. **Antrean Sinkronisasi Cepat:** Query `SELECT COUNT(*) FROM notes WHERE dirty = 1` atau pengambilan batch sinkronisasi hanya memindai *partial index* `idx_notes_dirty_sync_queue`, bukan 1000+ baris catatan yang sudah bersih (`dirty = 0`).
3. **Format Waktu ISO-8601:** Menyimpan `updated_at` sebagai ISO-8601 (`2026-11-30T16:26:00.000Z`) memungkinkan pengurutan string langsung di SQLite tanpa konversi tanggal berulang.

---

## 4. Analisis Trade-Off & Verifikasi Kritis

### A. Analisis Trade-Off Tiap Pilihan Storage
- **SharedPreferences:**
  - *Kelebihan:* API paling sederhana, tersedia resmi oleh tim Flutter, cocok untuk flag boolean/string kecil.
  - *Kekurangan:* Tidak transaksional untuk koleksi data, seluruh isi file XML/plist dimuat ke memori saat inisialisasi, tidak ada query/indeks.
- **Hive:**
  - *Kelebihan:* Sangat cepat untuk operasi read/write key-value berbasis objek biner, mendukung enkripsi AES-256 bawaan, dan menyediakan `watch()` untuk reaktivitas.
  - *Kekurangan:* Tidak mendukung query SQL atau agregasi kompleks, tidak memiliki relasi foreign key, dan seluruh box berisiko memakan memori jika tidak memakai `LazyBox`. Selain itu, pemeliharaan `hive` v2/v4 di ekosistem Flutter sempat mengalami fragmentasi (`hive_ce`).
- **sqflite:**
  - *Kelebihan:* Stabil, mature, memakai SQLite native (Android/iOS) tanpa code generation (`build_runner`), kontrol penuh atas indeks, transaksi, dan migrasi versi skema (`onUpgrade`).
  - *Kekurangan:* Mapping `Map<String, Object?>` manual rawan kesalahan penulisan nama kolom, tidak ada stream query otomatis (harus di-trigger melalui state management seperti Riverpod `AsyncNotifier`).
- **Drift:**
  - *Kelebihan:* Keamanan tipe terbaik di kelasnya, query SQL & relasi terverifikasi saat kompilasi, stream `.watch()` otomatis, serta mendukung in-memory testing secara native.
  - *Kekurangan:* Kurva belajar lebih tinggi dan ketergantungan pada `build_runner` yang menambah waktu build dan kompleksitas setup untuk project kecil-menengah.

### B. Mengapa `SharedPreferences` Ditolak untuk Data Koleksi?
`SharedPreferences` **ditolak secara tegas** untuk menyimpan koleksi catatan (`List<Note>`) karena beberapa alasan kritis:
1. **Beban Memori & Serialisasi O(N):** Menyimpan daftar catatan sebagai satu JSON string besar memaksa aplikasi melakukan `jsonDecode` dan `jsonEncode` seluruh 1000+ catatan setiap kali satu catatan ditambah, diubah, atau dihapus.
2. **Tidak Ada Atomicity & Risiko Korupsinya Tinggi:** Jika aplikasi *crash* di tengah penulisan ulang seluruh string JSON, seluruh koleksi catatan dapat hilang atau rusak.
3. **Tidak Ada Query & Filtering di Disk:** Menghitung catatan `dirty == true` atau mengurutkan berdasarkan `updated_at` harus dilakukan di RAM setelah memuat seluruh data.
4. **Batasan Platform:** `SharedPreferences` dibungkus di atas `NSUserDefaults` (iOS) dan `SharedPreferences` XML (Android) yang memang dirancang hanya untuk konfigurasi kecil, bukan database transaksional.

### C. Alasan Pemilihan Arsitektur Akhir
Project ini mengadopsi **arsitektur penyimpanan hibrida (Hybrid Storage Architecture)**:
- **`SharedPreferences` (`PrefsRepository`)** hanya menangani preferensi ringan (`dark_mode` dan `last_opened_at`).
- **`sqflite` (`DatabaseHelper` + `NoteRepository`)** menangani koleksi terstruktur (`notes` dan `cached_posts`) dengan dukungan transaksi, indeks, dan kolom `dirty` untuk sinkronisasi offline-first.
- **Pemisahan Layer (`Repository` + `Sync` + `State`)**: `NoteRepository` difokuskan hanya pada operasi CRUD lokal sehingga mudah diganti dengan `FakeNoteRepository` saat unit testing, sementara logika sinkronisasi dipisahkan ke `lib/data/sync.dart` dan state reaktif dikelola oleh Riverpod (`NoteAsyncNotifier`).
