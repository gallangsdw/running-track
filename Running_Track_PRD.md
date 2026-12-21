# Running Track – Product Requirements Document (PRD)

| | |
|---|---|
| **Versi** | 1.1 |
| **Tanggal** | 5 Desember 2026 |
| **Status** | Revisi Minor v1.1 — Penyelarasan Hi-Fi Wave 1 (Beranda & Detail Activity) |
| **Dokumen Terkait** | [Running_Track_UIUX_Document.md](file:///Users/gallangsadewa/Documents/anti%20gravity%20project/running%20track/Running_Track_UIUX_Document.md), [brainstorming_summary.md](file:///Users/gallangsadewa/Documents/anti%20gravity%20project/running%20track/brainstorming_summary.md), [style_tile.html](file:///Users/gallangsadewa/Documents/anti%20gravity%20project/running%20track/style_tile.html), [Running_Track_TRD.md](file:///Users/gallangsadewa/Documents/anti%20gravity%20project/running%20track/Running_Track_TRD.md) |
| **Wireframe Figma** | [Running Track Wireframe (20 Frame, 390 px)](https://www.figma.com/design/42UCORZmfpgY38iy21UYCw) |
| **Desain Hi-Fi (Figcraft)** | [Running Track – Wireframe (wave0 components).figcraft](file:///Users/gallangsadewa/Documents/anti%20gravity%20project/running%20track/Running%20Track%20%E2%80%93%20Wireframe%20%28wave0%20components%29.figcraft) (halaman `Hi-Fi – Wave 1`: `Beranda – Free`, `Beranda – Training`, `Detail Activity`) |

---

## Daftar Isi
1. [Ringkasan Eksekutif & Visi Produk](#1-ringkasan-eksekutif--visi-produk)
2. [Target Pengguna, Persona & Fase Rilis](#2-target-pengguna-persona--fase-rilis)
3. [Keputusan Integrasi Data & Matriks Ketersediaan Data](#3-keputusan-integrasi-data--matriks-ketersediaan-data)
4. [Resolusi Backlog Revisi Wireframe (#1–#6)](#4-resolusi-backlog-revisi-wireframe-16)
5. [Mode Aplikasi & State Machine](#5-mode-aplikasi--state-machine)
6. [Kebutuhan Fungsional & Acceptance Criteria](#6-kebutuhan-fungsional--acceptance-criteria)
7. [Non-Functional Requirements (NFR)](#7-non-functional-requirements-nfr)
8. [Rencana Validasi & Metrik Keberhasilan MVP](#8-rencana-validasi--metrik-keberhasilan-mvp)

---

## 1. Ringkasan Eksekutif & Visi Produk

**Running Track** adalah aplikasi *companion* pasca-lari untuk pelari rekreasional berbasis data yang menggunakan smartwatch Huawei (target awal: **Huawei Watch Fit 4** pada HP **Samsung Galaxy S25 FE**). Aplikasi ini **bukan pelacak GPS saat berlari** — sebelum dan selama berlari, pengguna tetap berfokus pada jam tangannya. Running Track dibuka **setelah lari** untuk menerjemahkan data mentah menjadi pemahaman latihan dan keputusan program berikutnya.

**Tagline Produk:** *"Build by runner for runners"*
**Konsep Inti:** *"Dampak, bukan sekadar data."*

Setiap aktivitas lari di Running Track wajib menjawab tiga pertanyaan secara berurutan:
1. **Apa yang terjadi?** (Jarak, pace, distribusi zona, profil detak jantung & elevasi)
2. **Apa dampaknya?** (Level dampak fisiologis, estimasi waktu pulih, kesesuaian dengan target sesi, beserta alasan transparan lewat `"Kenapa?"`)
3. **Apa selanjutnya?** (Penyesuaian kesiapan, jadwal sesi berikutnya, atau pergeseran rencana latihan secara aman)

**Prinsip Desain yang Mengikat Implementasi:**
- **Dampak di atas data:** Verdict dan level dampak muncul lebih dulu, diikuti metrik pendukung.
- **Grafik sebagai elemen utama:** Visualisasi data menjadi pusat interaksi di `Detail Activity` dan `Performa`.
- **Tenang & terbaca (*dark-first, calm data*):** Minim distraksi visual, angka tabular presisi, palet konsisten (pace = biru, HR = koral, aksen hijau = aksi & kebugaran, zona = palet sejuk → hangat).
- **Transparan (*explainable*):** Setiap verdict dan skor buatan engine wajib menampilkan input dan ambang batas pemicunya.
- **Non-sosial:** Tanpa feed sosial, like, komentar, leaderboard, atau gamifikasi.

---

## 2. Target Pengguna, Persona & Fase Rilis

### 2.1 Persona & Konteks Penggunaan
- **Profil:** Pelari rekreasional berbasis data (3–5 lari/minggu, hingga 5 sesi saat fase *peak*) yang menyiapkan target race (5K, 10K, Half Marathon, atau Full Marathon).
- **Ekosistem perangkat awal:** Smartwatch **Huawei Watch Fit 4** + aplikasi **Huawei Health** di Android (**Samsung Galaxy S25 FE**), terhubung ke **Intervals.icu** sebagai bridge cloud resmi.
- **Pain point yang diselesaikan:**
  - Sulit menyusun program latihan terstruktur tanpa menjadi pelatih ahli.
  - Tampilan Huawei Health kurang nyaman untuk analisis mendalam; Intervals.icu sangat lengkap tetapi terlalu berorientasi web/desktop.
  - Membutuhkan insight dampak yang jelas dan bisa dijelaskan dari tiap sesi lari.

### 2.2 Roadmap & Cakupan Rilis

| Fase | Target Pengguna & Platform | Cakupan Utama |
|---|---|---|
| **Fase 1: MVP Mobile** | Pemakaian pribadi (Samsung S25 FE + Huawei Watch Fit 4) & uji coba tertutup | Aplikasi mobile **Flutter (Android APK / Play Store Internal Testing)** + Backend **NestJS** + PostgreSQL (Neon Free) + Cloudflare R2. Integrasi **Intervals.icu** (API Key) + impor `.fit`/`.tcx`/`.gpx`/`.zip`. Seluruh 4 tab (`Beranda`, `Plan`, `Performa`, `Profil`), 4 mode (`Free`, `Training`, `Recovery`, `Jeda`), Rule-based Impact Engine, Zone Model, Wizard Block (6 metodologi), Gear sepatu/pakaian. |
| **Fase 1.5: Komunitas Kecil & iOS** | Komunitas pelari tertutup lintas jam (Huawei, Garmin, Coros, Polar via Intervals.icu) | Aktivasi login **OAuth 2.0 Intervals.icu** di onboarding, multi-user tenant penuh, build **iOS (TestFlight)** saat dibutuhkan, opsi migrasi hosting ke VPS/Railway Hobby, opsional reader **Android Health Connect** untuk pengguna JoyoFit. |
| **Fase 2: Web Companion** | Pengguna yang membutuhkan analisis layar lebar | Aplikasi web **Vue 3 + TypeScript** ala Intervals.icu (tabel aktivitas padat, zoom/brush grafik resolusi penuh per 1 detik, drag/overview kalender tahunan) yang mengonsumsi API backend yang sama. |

### 2.3 Explicitly Out of Scope (Di Luar MVP)
1. **Pelacakan lari langsung (live GPS/HR tracker) di HP** atau komunikasi Bluetooth (BLE) langsung ke jam Huawei (*reverse-engineering* seperti Gadgetbridge/JoyoFit tidak diadopsi ke dalam kode Running Track karena kewajiban *unbind* Huawei Health, risiko putus firmware, dan implikasi lisensi AGPL-3.0).
2. **Integrasi langsung Huawei Health Kit REST API** sebagai jalur utama MVP (diblokir kebijakan Huawei: data GPS/workout lanjutan mensyaratkan akun Enterprise/badan usaha serta rilis wajib di AppGallery).
3. **Push workout terstruktur ke jam Huawei** (`Plan` hanya menjadi panduan dan catatan pribadi).
4. **Fitur sosial, feed komunitas, challenge, atau gamifikasi.**
5. **Integrasi cuaca otomatis** untuk rekomendasi pakaian di Gear.
6. **Push notification FCM otomatis** saat aplikasi tertutup pada Fase 1 MVP (sinkronisasi berjalan otomatis saat app dibuka + *pull-to-refresh*).
7. **Insight berbasis AI/LLM generatif** pada Fase 1 MVP (dikunci menggunakan mesin **Rule-based murni**).
8. **Pelacakan aksesori non-sepatu/pakaian** (mis. footpod, chest strap terpisah sebagai entitas gear).

---

## 3. Keputusan Integrasi Data & Matriks Ketersediaan Data

### 3.1 Alur Data Resmi MVP

```mermaid
flowchart LR
  W["Smartwatch Huawei Fit 4"] -->|"Bluetooth otomatis"| HH["Huawei Health App"]
  HH -->|"Health Service Kit Webhook (hitungan detik)"| INT["Intervals.icu Cloud"]
  INT -->|"REST API (API Key / OAuth 2.0)"| BE["Running Track Backend (NestJS)"]
  FILE["Ekspor Manual (.FIT / .TCX / .GPX / .ZIP)"] -->|"Impor arsip > 1 tahun"| BE
  BE <-->|"REST API + Cache SQLite"| APP["Running Track Mobile (Flutter)"]
```

**Catatan Teknis Kritis untuk Alur Pengguna:**
- **Dilarang via Strava:** Koneksi di Intervals.icu **wajib langsung dari Huawei Health ke Intervals.icu** (bukan `Huawei → Strava → Intervals.icu`), karena kebijakan API Strava memblokir pengiriman webhook dan akses API pihak ketiga atas aktivitas bersumber dari Strava.
- **Batas Riwayat Awal Huawei (1 Tahun):** API Huawei ke Intervals.icu hanya menarik riwayat maksimal **1 tahun ke belakang** saat koneksi pertama kali. Arsip lari lebih dari 1 tahun dimasukkan lewat fitur **Impor File** (`.fit`, `.tcx`, `.gpx`, `.zip`).
- **Arsitektur Adaptif (`DataProvider`):** Backend memakai pola *adapter* sehingga di masa depan dapat menambah sumber lain (mis. *Android Health Connect* / *Huawei Health Kit Enterprise*) tanpa mengubah modul metrik maupun UI.

### 3.2 Matriks Ketersediaan Data (Referensi Revisi Wireframe UI/UX)

Tabel ini menjawab Open Questions #1–#6 dari dokumen UI/UX sebagai kontrak data resmi antara tim Produk/UI-UX dan Engineering:

| Data / Metrik | Sumber Data | Resolusi / Batas Teknis | Dipakai di Layar Mana | Status Implementasi |
|---|---|---|---|---|
| **Rute GPS (Lat/Lng)** | Intervals.icu (dari Huawei Health) / File | Interval 1 detik selama sesi aktif; ~400–600 titik untuk grafik mobile, penuh di Web | `Detail Activity` (Peta & Scrubber) | **Tersedia Langsung** |
| **Heart Rate (HR)** | Intervals.icu (dari Huawei Health) / File | Jam Huawei merekam ~5 detik sekali; backend menginterpolasi linear ke 1 detik (gap > 30 dtk dikosongkan). Bisa kosong jika lari tanpa sensor HR | `Detail Activity` (Grafik, Zona HR, HR Drift), `Performa` (Pace pada HR sama) | **Tersedia Langsung** (dengan fallback `"Perkiraan"`) |
| **Pace & Kecepatan** | Intervals.icu / File | Dihitung & di-smooth (rolling median/EMA) dari stream jarak/kecepatan 1 detik | Kartu Beranda, `Detail Activity` (Grafik, Lap) | **Tersedia Langsung** |
| **Elevasi / Ketinggian** | Intervals.icu / File | Per detik (dari GPS/barometer jam) | `Detail Activity` (Area elevasi di grafik, Total Elevation Gain/Loss, GAP) | **Tersedia Langsung** |
| **Cadence (SPM)** | Intervals.icu / File | Per detik (steps per minute, jika terekam jam) | `Detail Activity` (`Detail teknis` & tabel lap) | **Tersedia Langsung** (opsional per file) |
| **Lap / Split** | Intervals.icu / File | Per lap otomatis (tiap 1 km) atau lap manual dari jam | `Detail Activity` (Tabel Lap / Interval) | **Tersedia Langsung** |
| **Sleep Duration & Sleep Score** | Intervals.icu Wellness | Harian (sinkron otomatis dari Huawei Health) | `Beranda` (Tile `Sleep score`), input kalkulasi `Recovery Time` & `Readiness` | **Tersedia Langsung** |
| **Resting HR (RHR)** | Intervals.icu Wellness | Harian | Input `Readiness`, batas bawah HR Zona (Karvonen) | **Tersedia Langsung** |
| **VO2max (estimasi jam)** | Intervals.icu Wellness | Diperbarui saat Huawei merekam lari outdoor memenuhi syarat | `Profil` / `Performa` (referensi tambahan) | **Tersedia Langsung** (opsional) |
| **HRV Harian (rMSSD)** | Intervals.icu Wellness | **Terbatas:** API Huawei sering tidak mengekspos HRV harian secara konsisten untuk semua seri/region | Tidak dijadikan syarat wajib MVP; hanya dipakai jika nilai tersedia | **Terbatas** (Opsional) |
| **Riwayat Lari > 1 Tahun** | Upload File Manual | API Huawei dibatasi 1 tahun ke belakang; arsip lama perlu upload `.fit`/`.tcx`/`.gpx`/`.zip` | `Onboarding`, `Profil` (Impor Riwayat), `Performa` (PB & tren jangka panjang) | **Terbatas** (Via Impor File) |
| **GAP & NGP** | Metrics Engine (BE) | Dihitung dari kemiringan elevasi memakai kurva Minetti | `Detail Activity` (`Detail teknis`), basis kalkulasi `rTSS` | **Dihitung Engine** |
| **Training Load (`rTSS` & `hrTSS`)** | Metrics Engine (BE) | 100% dihitung sendiri dari stream + Zone Model user; `rTSS` utama, `hrTSS/TRIMP` pendamping | `Beranda` (Tile `Training load`), `Detail Activity`, input `CTL`/`ATL` | **Dihitung Engine** |
| **Fitness (`CTL`), Fatigue (`ATL`), Form (`TSB`)** | Metrics Engine (BE) | EWMA harian ($\tau = 42$ hari untuk CTL, $\tau = 7$ hari untuk ATL) | `Performa` (Kurva Kebugaran), input `Readiness` & `Norwegian Guard` | **Dihitung Engine** |
| **Recovery Time (jam)** | Metrics Engine (BE) | Dihitung dari Load sesi + penalti waktu Z4/Z5 + penalti HR Drift, dimodulasi Sleep Score, meluruh per jam | `Beranda` (Tile `Recovery time`), Kartu Lari Terbaru (`Pulih ±X jam`) | **Dihitung Engine** |
| **Readiness Score & Status** | Metrics Engine (BE) | Komposit TSB (40%) + Sleep Score (30%) + deviasi RHR vs baseline 14 hari (30%) | `Beranda` (Tile `Readiness`: `Optimal` / `Cukup` / `Perlu pulih`) | **Dihitung Engine** |
| **HR Drift / Decoupling & Efficiency Factor (EF)** | Metrics Engine (BE) | Dihitung dari segmen stabil setelah 10 mnt pemanasan; `EF = NGP / Avg HR` | `Detail Activity` (Anotasi drift & `Detail teknis`), `Performa` (Grafik *Pace pada HR sama*) | **Dihitung Engine** |
| **Verdict Dampak & Faktor `"Kenapa?"`** | Impact Engine (BE) | Rule-based deterministik dari zona aktual, Load vs ATL, HR Drift, dan target sesi rencana | Kartu Beranda, `Detail Activity` (Kartu Dampak + Bottom sheet `"Kenapa?"`) | **Dihitung Engine** |
| **Rekor Personal Best (PB)** | Metrics Engine (BE) | Deteksi *sliding window* tercepat untuk 1K, 5K, 10K, Half Marathon, Full Marathon | Kartu Beranda (badge `PB`), `Performa` (Daftar Rekor PB) | **Dihitung Engine** |

---

## 4. Resolusi Backlog Revisi Wireframe (#1–#6)

Keputusan teknis berikut menutup seluruh item terbuka pada [Running_Track_UIUX_Document.md Bagian 12](file:///Users/gallangsadewa/Documents/anti%20gravity%20project/running%20track/Running_Track_UIUX_Document.md#L190-L202) agar wireframe Figma dapat langsung direvisi menuju desain *high-fidelity*:

| # | Catatan Review UI/UX | Keputusan Final PRD & TRD |
|---|---|---|
| **1** | Apakah ada AI insight tiap latihan? | **Dikunci: Rule-based murni untuk MVP.** Cepat, konsisten, bekerja tanpa biaya token AI, bisa di-unit-test, dan setiap kalimat terhubung langsung ke angka aktual serta ambang batas. |
| **2** | Chip `"Kenapa?"` tanpa tujuan | **Membuka Bottom Sheet Penjelasan Verdict** berisi: judul verdict, ringkasan 1 kalimat, dan daftar terstruktur faktor pemicu (`Nama Metrik`, `Nilai Aktual`, `Ambang Batas / Target`, `Status`). |
| **3** | `"Detail teknis"` & `"Penjelasan"` tanpa tujuan | **Expandable Inline Section** di dalam `Detail Activity`: `"Detail teknis"` membuka metrik lanjutan (`NGP`, `GAP`, `IF`, `rTSS`, `hrTSS`, `HR Drift %`, `Efficiency Factor`, `Avg Cadence`, `Elevation Gain/Loss`); `"Penjelasan"` membuka glosarium ringkas arti metrik tersebut dalam bahasa awam. |
| **4** | Kartu lari terbaru terlalu padat teks insight | **Kartu Beranda hanya menampilkan ringkasan padat (selaras Hi-Fi Wave 1):** Header `Tanggal · Tipe Lari` + badge `PB` (bila ada) → **Jarak · Pace · Waktu** → **Blok Level Dampak** (**bar dampak 5 segmen** + label level + estimasi pulih + badge status sesi `Sesuai rencana` / `Tambahan` / `Perkiraan`) → **mini bar chart split** per lap/km. Paragraf narasi insight dipindahkan ke `Detail Activity`. |
| **5** | `Detail Activity` kurang rinci | **Diperkaya sesuai Matriks Data §3.2 & urutan Hi-Fi Wave 1:** `Ringkasan 3 Kolom` (`Jarak`, `Pace`, `Dampak`) → `Strip 4 Metrik Sekunder` (`Waktu`, `HR rata/maks`, `Elevasi`, `Cadence`) → `Peta Rute` → `Kartu Dampak` (verdict, estimasi pulih, narasi rule-based, preview sesi besok bila Mode Training, chip `"Kenapa?"`, & chip `"Atur zona"`) → **3 Panel Grafik Terpisah** (`Pace`, `Detak Jantung`, `Elevasi`, tersinkron 1 scrubber ke peta & haptic) → **Bar Distribusi 5 Zona (1 baris)** → **Tabel 5 Lap pertama (+ lipat sisanya `… N lap`)** → **Akordeon `Detail teknis` & `Penjelasan`**. |
| **6** | `Detail Activity` & `Performa` kurang data-oriented | **`Performa` diperkaya dengan:** 1) Kurva Fitness (`CTL`), Fatigue (`ATL`), dan Form (`TSB`) + pita `Zona Optimal`; 2) Grafik batang Volume (km & jam per minggu/bulan); 3) Grafik bar tumpuk Distribusi Intensitas Zona per minggu; 4) Grafik tren *Pace pada HR sama* (`Efficiency Factor` pada lari aerobik); 5) Tabel & badge Rekor PB (1K, 5K, 10K, HM, FM). |

---

## 5. Mode Aplikasi & State Machine

Running Track memiliki 4 mode yang mengatur fokus tampilan tab `Beranda`, `Plan`, dan `Performa`. Perpindahan antara `Free` dan `Training` berjalan otomatis; masuk ke `Jeda` bersifat manual.

```mermaid
stateDiagram-v2
  [*] --> Free: Selesai Onboarding
  Free --> Training: Selesai Wizard Block
  Training --> Recovery: Tanggal Event Race Tercapai atau Selesai
  Recovery --> Free: Masa Recovery Selesai - default 7 hari - atau Dilewati Manual
  Training --> Free: Hapus atau Batalkan Plan
  Recovery --> Free: Hapus atau Batalkan Plan
  Free --> Jeda: Aktifkan Mode Jeda - cedera, sakit, atau sibuk
  Training --> Jeda: Aktifkan Mode Jeda
  Jeda --> Free: Akhiri Jeda, lanjutkan block, atau Hapus Plan
```

| Mode | Pemicu Masuk | Perilaku UI Utama |
|---|---|---|
| **Free** | Default setelah onboarding, setelah fase `Recovery` selesai, atau setelah pengguna menghapus/membatalkan plan aktif. | `Beranda`: Tile lebar menampilkan tren volume/beban mingguan. `Plan`: Ajakan memulai block baru (`Wizard Block`) + riwayat race. `Performa`: Tren umum & PB. |
| **Training** | Pengguna menyelesaikan `Wizard Block` (menetapkan event, tanggal, target, & metodologi). | `Beranda`: Tile lebar menampilkan hitung mundur event, nama fase (`Base`/`Build`/`Peak`/`Taper`), dan sesi berikutnya (+ saran pakaian & aksi `Lihat sesi`). `Plan`: Kalender aktif, progres fase, sesi terencana, prompt hari kosong, & kontrol auto-shift/Jeda. |
| **Recovery** | Otomatis saat tanggal race pada `Training Block` berakhir (atau ditandai selesai oleh pengguna). | Masa pemulihan pasca-race (default 7 hari, intensitas dibatasi ke Easy/Rest). Tile lebar menyoroti pemulihan & status race selesai sebelum otomatis kembali ke `Free`. |
| **Jeda** | Dipicu manual melalui sheet Mode Jeda (memilih alasan: `Cedera`, `Sakit`, `Sibuk` dan estimasi durasi). | Target harian dibekukan tanpa penalti *missed session*; tidak ada prompt *"skip atau belum tercatat?"*; aktivitas lari yang tetap masuk dicatat sebagai `Tambahan`. |

---

## 6. Kebutuhan Fungsional & Acceptance Criteria

### `FR-01` Onboarding, Autentikasi & Koneksi Data
- **FR-01.1 Autentikasi Akun:** Pengguna dapat mendaftar dan masuk menggunakan **Email + Password** atau **Google Sign-In** (sesi dikelola dengan JWT + Refresh Token).
- **FR-01.2 Koneksi Intervals.icu:** Saat onboarding maupun dari tab `Profil`:
  - Tersedia panduan 2 langkah cara menghubungkan **Huawei Health (Health Service Kit) → Intervals.icu** disertai peringatan eksplisit agar **tidak menghubungkan lewat Strava**.
  - Pengguna dapat menautkan akun Intervals.icu melalui **Personal API Key** (MVP Fase 1) atau **OAuth 2.0** (Fase 1.5+).
  - Sistem memvalidasi kredensial ke API Intervals.icu sebelum menyimpan (dienkripsi di backend).
- **FR-01.3 Impor Riwayat Latar Belakang:** Segera setelah koneksi valid, backend menjalankan impor seluruh riwayat aktivitas & wellness yang tersedia (hingga 1 tahun dari Huawei API) di latar belakang; UI menampilkan status progres non-blocking sehingga pengguna bisa langsung melanjutkan ke **Wizard Zona** lalu masuk ke **Beranda**.
- **FR-01.4 Impor File Manual:** Pengguna dapat mengunggah file `.fit`, `.tcx`, `.gpx`, atau `.zip` berisi kumpulan arsip lari (khususnya riwayat > 1 tahun dari ekspor Huawei Health). Aktivitas duplikat otomatis disaring.

**Acceptance Criteria `FR-01`:**
- Pengguna baru dapat menyelesaikan seluruh flow onboarding hingga melihat data di Beranda tanpa memblokir UI selama proses impor riwayat berjalan.
- Jika pengguna memasukkan API Key tidak valid, sistem menampilkan pesan kesalahan yang jelas tanpa menyimpan kredensial.
- Jika terdeteksi aktivitas yang di-block oleh kebijakan Strava di Intervals.icu, sistem memberi tahu pengguna untuk beralih ke koneksi langsung Huawei Health → Intervals.icu.

---

### `FR-02` Tab Beranda
- **FR-02.1 Grid Tile Status 2 Kolom (Tanpa Carousel) — Visual Gradasi & Interactive Bottom Sheet:** Menampilkan tepat 4 tile ringkas dengan pembedaan visual halus dan dukungan tap untuk penjelasan transparan:
  1. `Recovery time` (dalam jam, hasil engine; berkurang bertahap seiring waktu).
  2. `Readiness` (`Optimal` / `Cukup` / `Perlu pulih`, disertai warna indikator & teks).
  3. `Training load` (beban saat ini dibanding target/rata-rata ATL, mis. `48 / 52`).
  4. `Sleep score` (skor terbaru dari wellness Intervals.icu, atau `—` jika tidak tersedia hari ini).
  - **Identitas Visual & Gradasi Berwarna Solid (*Solid-Tinted Gradient*):** Tiap tile menggunakan permukaan gradasi berwarna yang tegas & solid di atas `--surface` dan *border tint* yang jelas selaras dengan palet `style_tile.html` (Dark & Light mode, tetap nyaman dibaca/*calm data* dan bukan neon), tanpa bergantung pada warna saja untuk menyampaikan status:
    - `Recovery time`: adaptif terhadap sisa jam pulih (hijau `--accent` saat pulih `≤ 0.5 jam`, biru `--pace` saat pemulihan normal, oranye `--z4` saat `≥ 24 jam`, netral `--muted` saat kosong).
    - `Readiness`: adaptif terhadap status kesiapan (`Optimal` → `--accent`, `Cukup` → `--warning`, `Perlu pulih` → `--hr`, kosong → `--muted`).
    - `Training load`: identitas kategori beban/kelelahan (`--fatigue`).
    - `Sleep score`: identitas kategori tidur/pemulihan (`--z1` / biru sejuk; `--muted` saat kosong).
    - Setiap tile menampilkan **affordance tap halus** (ikon info/chevron kecil di pojok kanan atas sejajar label).
  - **Interaksi Tap → Bottom Sheet Penjelasan Tile:** Mengetuk salah satu dari 4 tile membuka **Bottom Sheet Penjelasan** (konsisten dengan pola transparan `"Kenapa?"` di `Detail Activity`) yang selalu menjawab 3 bagian terstruktur: **(1) Apa maksud metrik ini?** (bahasa awam), **(2) Datanya & perhitungannya dari mana?** (sumber data + breakdown angka aktual, bobot, & ambang batas), dan **(3) Apa insight & saran aksinya saat ini?** (1–2 kalimat rule-based deterministik):
    - **`Recovery time`:** Arti estimasi jam pulih; breakdown `BaseHours` (dari `Load` lari terakhir + penalti `Z4+Z5` + penalti `HR Drift`), modulasi `SleepScore` hari berikutnya (`≥ 80` kurangi `10%`, `< 60` tambah `15%`), dan peluruhan per jam sejak lari terakhir selesai (beserta nama aktivitas pemicu); serta saran intensitas lari hari ini.
    - **`Readiness`:** Arti skor `0–100` & kategori (`Optimal` / `Cukup` / `Perlu pulih`); breakdown 3 komponen & bobot (`Form/TSB 40%`, `Sleep Score 30%`, `Deviasi RHR vs baseline 14 hari 30%`, termasuk keterangan eksplisit bila terjadi redistribusi bobot saat wellness kosong); serta insight kesiapan hari ini.
    - **`Training load`:** Arti format `Beban Hari Ini / Rata-rata Harian (ATL)` (mis. `48 / 52`); konteks `CTL` (kebugaran 42 hari) & `TSB` (form + status `Segar`/`Optimal`/`Lelah`), rasio beban hari ini terhadap `ATL`; serta insight apakah beban hari ini ringan/seimbang/tinggi.
    - **`Sleep score`:** Arti skor tidur & durasi tidur (`jam mnt`); sumber data (`Huawei Health → Intervals.icu`) + tanggal rekaman tidur; dampak skor tidur terhadap `Readiness` (`30%`) dan `Recovery time` (`≥ 80` kurangi `10%`, `< 60` tambah `15%`); serta fallback jelas bila data tidur hari ini belum masuk (`—`).
- **FR-02.2 Tile Lebar Dinamis per Mode & Prompt Hari Kosong (Hi-Fi Wave 1):** Berubah otomatis sesuai mode aktif (`Free`, `Training`, `Recovery`, `Jeda`):
  - **Mode `Free`:** Menampilkan eyebrow `SARAN HARI INI`, **saran latihan harian deterministik** (mis. `Easy 6–8 km · Z2 · 5:50–6:20`), teks progres volume terhadap target mingguan (`Minggu ini 12 / 20 km`) beserta **progress bar mingguan**, dan CTA `Punya event? Buat program`.
  - **Mode `Training`:** Menampilkan eyebrow jadwal, minggu berjalan, dan fase aktif (mis. `BESOK · MINGGU 6/12 · BUILD`), judul sesi berikutnya (mis. `Threshold 3×10' @ 4:50/km`), ringkasan **progres event (%) + estimasi waktu finish** (`Event 42% · Est. finish 1:55`) beserta **progress bar block**, tag saran pakaian (jika ada), dan CTA `Lihat sesi`.
  - **Prompt Hari Kosong di Beranda (Mode `Training`):** Bila ada sesi terlewat berstatus `needs_confirmation`, tampilkan banner prompt inline langsung di bawah Tile Lebar (mis. `"Rab 20 Nov: Easy 6 km belum ada lari. Skip, atau belum tercatat?"` dengan tombol aksi **`Skip`** dan **`Belum tercatat`**) agar pengguna dapat merespons langsung tanpa harus membuka tab `Plan`.
  - **Mode `Recovery` & `Jeda`:** Menampilkan status pemulihan pasca-race atau status pembekuan latihan sementara sesuai aturan §5.
- **FR-02.3 Kartu Lari Terbaru & Riwayat Dikelompokkan per Minggu:**
  - **Kartu Lari Terbaru:** Menampilkan header `Tanggal · Tipe Lari` (mis. `KAM 21 NOV · THRESHOLD`) + badge `PB` (bila ada) → metrik 3 kolom (`Jarak`, `Pace`, `Waktu`) → Blok **Level Dampak** dengan **bar dampak 5 segmen**, label level (`Ringan`–`Sangat Berat`), estimasi pulih (`Pemulihan ±24 jam`), dan badge status sesi (`Sesuai rencana` di Mode Training, atau `Tambahan` / `Perkiraan` bila relevan) → **mini bar chart split** (per km/lap) di bagian bawah kartu.
  - **Riwayat Aktivitas per Minggu:** Daftar aktivitas lebih lama dikelompokkan berdasarkan minggu kalender dengan header rentang tanggal + total volume minggu tersebut (mis. `Minggu 18–24 Nov · 32 km` pada Mode Free, atau `32 / 45 km` pada Mode Training). Setiap baris riwayat menampilkan tanggal, **judul/tipe tiap lari** (mis. `Tempo 8.0 km`, `Long run`), badge `Tambahan` bila di luar sesi rencana utama, serta jarak & pace.
- **FR-02.4 Sinkronisasi Otomatis saat Dibuka & Pull-to-Refresh:** Setiap aplikasi dibuka (foreground) atau ditarik ke bawah, aplikasi melakukan sinkronisasi delta dari backend (dan memicu tarik aktivitas terbaru dari Intervals.icu jika webhook tertunda).

**Acceptance Criteria `FR-02`:**
- Saat membuka aplikasi dalam kondisi offline atau jaringan lambat, 4 tile + daftar aktivitas terakhir tampil dalam < 300 ms dari cache lokal SQLite, dan mengetuk salah satu tile tetap dapat membuka Bottom Sheet Penjelasan menggunakan data detail tile yang tersimpan di cache Drift.
- Keempat tile menampilkan gradasi berwarna solid dan *border tint* yang membedakan antar-metrik secara tegas & mudah dipindai (baik di Dark Mode maupun Light Mode), dengan kontras angka tabular yang tetap tinggi dan status yang tidak bergantung pada warna saja.
- Mengetuk masing-masing tile (`Recovery time`, `Readiness`, `Training load`, `Sleep score`) membuka Bottom Sheet Penjelasan yang menampilkan arti metrik, sumber & breakdown angka aktual (atau fallback jelas saat data kosong/`—`), serta insight & saran aksi rule-based deterministik.
- Mode `Free` menampilkan saran harian deterministik + progress bar mingguan; Mode `Training` menampilkan progres minggu/event (`Minggu X/Y`), estimasi waktu finish, dan prompt hari kosong langsung di Beranda saat terdapat sesi `needs_confirmation`.
- Kartu lari terbaru tidak memuat paragraf teks insight panjang; kartu menampilkan tipe lari, bar dampak 5 segmen, dan mini bar chart split, sedangkan riwayat di bawahnya terkelompok per minggu dengan judul/tipe masing-masing lari.

---

### `FR-03` Detail Activity & Engine Dampak (Rule-Based)
Urutan tampilan halaman mengikuti tata letak `Hi-Fi – Wave 1`: **Ringkasan 3 Kolom → Strip 4 Metrik Sekunder → Peta Rute → Kartu Dampak → 3 Panel Grafik Terpisah → Bar Zona 1 Baris → Tabel 5 Lap (+ lipat sisanya) → Akordeon `Detail teknis` & `Penjelasan`**.

- **FR-03.1 Ringkasan Utama 3 Kolom & Strip 4 Metrik Sekunder:**
  - Header menampilkan tombol kembali, `Tanggal · Tipe Lari` (mis. `Kam 21 Nov · Threshold`), dan menu aksi `•••` (catatan & gear).
  - **Ringkasan 3 Kolom:** `Jarak → Pace → Dampak` (`10.2 km`, `4:58 /km`, `Sedang`).
  - **Strip 4 Metrik Sekunder:** `Waktu` (`51:10`), `HR rata / maks` (`164 / 181`), `Elevasi` (`+82 m`), dan `Cadence` (`176`).
- **FR-03.2 Peta Rute & Kartu Dampak:**
  - **Peta Rute:** Menampilkan jalur GPS dark-mode yang penanda posisinya bergerak real-time mengikuti scrubber grafik.
  - **Kartu Dampak:** Tepat di bawah peta; menampilkan label `DAMPAK` + badge verdict (`Sesuai rencana` / `Lebih keras` / `Di bawah target` / `Tambahan`), subjudul `Beban <level> · Pulih ±X jam`, narasi insight rule-based, **preview sesi besok** pada Mode Training bila ada sesi terjadwal (mis. `Besok: Easy 5 km`), chip **`Kenapa?`** (membuka bottom sheet berisi faktor pemicu: `Nama Metrik`, `Nilai Aktual`, `Ambang Batas / Target`, `Status`), serta chip **`Atur zona`** (pintasan menuju pengaturan Zone Model di Profil; ditambah chip `Perkiraan` bila data HR kosong).
- **FR-03.3 Tiga Panel Grafik Terpisah & Scrubber Tersinkron:**
  - Menampilkan **3 panel grafik terpisah secara vertikal** di bawah section `GRAFIK`:
    1. **Panel `PACE`:** garis biru dengan ringkasan rata-rata & garis putus-putus target pace sesi (mis. `rata 4:58 /km · target 4:50`).
    2. **Panel `DETAK JANTUNG`:** garis koral dengan ringkasan rata/maks bpm (mis. `rata 164 · maks 181 bpm`), badge `drift +X%`, serta penanda visual titik mulai drift.
    3. **Panel `ELEVASI`:** area abu-abu dengan total kenaikan elevasi (`naik +82 m`).
  - Panel `PACE` dan `DETAK JANTUNG` menampilkan garis & area abu-abu profil elevasi di latar sebagai pembanding topografi.
  - Menggeser jari (*scrubber*) di salah satu panel menyinkronkan garis vertikal & tooltip nilai presisi pada **ketiga panel sekaligus**, menggerakkan marker posisi di Peta Rute secara real-time, dan memicu haptic ringan pada batas lap/km serta titik anotasi drift.
- **FR-03.4 Distribusi Zona (Bar 1 Baris & Bottom Sheet Detail Zona) & Tabel 5 Lap (+ Lipat Sisanya):**
  - **Distribusi Zona (Bar 1 Baris):** Menampilkan stacked bar ringkas **1 baris** dengan 5 label (`Z1`–`Z5`, di mana pada model `HR Zones / % LTHR`, `Z5` merupakan agregat `Z5a + Z5b + Z5c`) beserta persentase agar tampilan 390 px tetap bersih; bila data HR kosong atau coverage HR `< 50%`, fallback ke zona pace + label `Perkiraan`.
  - **Bottom Sheet Detail Zona (Tap pada Kartu/Bar Distribusi Zona):** Mengetuk kartu atau bar Distribusi Zona membuka Bottom Sheet rincian zona:
    - Saat **`HR Zones / % LTHR`** aktif (`isEstimated == false`), tampilkan **7 zona Friel penuh**: `Z1` (`Pemulihan`), `Z2` (`Aerobik`), `Z3` (`Tempo`), `Z4` (`Sub-Threshold`), `Z5a` (`Super-Threshold`), `Z5b` (`VO2 Max`), dan `Z5c` (`Anaerobik`).
    - Saat model berbasis pace atau fallback `Perkiraan` (`isEstimated == true`), tampilkan **5 zona (`Z1`–`Z5`)**.
    - Setiap baris menampilkan: nama & deskripsi singkat manfaat zona, **durasi presisi (`mm:ss`)**, **persentase (`%`)**, bar proporsional, **rentang batas personal pelari** (`bpm` saat berbasis HR atau `mm:ss /km` saat berbasis pace), penanda sumber zona (`Berbasis HR (% LTHR)` vs `Perkiraan (Pace)`), serta tombol pintasan **`Atur zona`**.
  - **Tabel Lap / Split:** Menampilkan kolom `Lap`, `Jarak`, `Pace`, `HR`, `Cad`, `Elev` untuk **5 lap pertama**, dan **melipat sisa lap** ke baris ringkas expandable (`… N lap`) agar pengguna dapat membuka seluruh lap bila diperlukan tanpa membuat halaman terlalu panjang.
- **FR-03.5 Akordeon `"Detail teknis"` & `"Penjelasan"`:** Mengetuk masing-masing akordeon di bagian bawah membuka panel inline di halaman yang sama (`Detail teknis · 9 metrik` berisi `NGP`, `GAP`, `IF`, `rTSS`, `hrTSS`, `HR Drift %`, `Efficiency Factor`, `Avg Cadence`, `Elevation Gain/Loss`; `Penjelasan · 6 istilah` berisi glosarium ringkas dalam bahasa awam).

**Acceptance Criteria `FR-03`:**
- Aktivitas tanpa data HR atau dengan coverage HR `< 50%` tetap bisa dianalisis menggunakan `rTSS` dan fallback ke zona pace, serta konsisten menampilkan chip `Perkiraan` dan menyembunyikan metrik `HR Drift`.
- Scrubbing pada salah satu dari 3 panel grafik menggerakkan garis scrubber pada seluruh panel dan marker pada peta rute pada 60fps.
- Mengetuk kartu/bar Distribusi Zona membuka Bottom Sheet rincian **7 zona (`Z1–Z4, Z5a–Z5c`)** dalam `bpm` saat `HR Zones / % LTHR` aktif (`isEstimated == false`), atau **5 zona (`Z1–Z5`)** dalam `/km` saat model pace / fallback `Perkiraan`, lengkap dengan durasi `mm:ss`, persentase, dan tombol pintasan `Atur zona`.
- Tabel Lap menampilkan maksimal 5 baris awal secara default dan memungkinkan pengguna memperluas sisa lap yang terlipat; chip `Atur zona` menavigasi ke pengaturan Zone Model.

---

### `FR-04` Tab Plan, Wizard Block & Auto-Shift
- **FR-04.1 Wizard Block (4 Langkah):**
  1. Target Event (nama, jarak 5K/10K/HM/FM/custom, tanggal race, target waktu/pace).
  2. Ketersediaan & Riwayat Singkat (hari latihan per minggu, hari long run, jam/volume mingguan awal, serta toggle **Strength Training Pendamping (Dumbbell-Only)** / `includeStrength` yang aktif secara default untuk menjadwalkan latihan kekuatan pelari dengan alat terbatas sepasang dumbbell + bodyweight).
  3. Pilihan Metodologi: **Threshold** (rekomendasi default), **Polarized**, **Pyramidal**, **Norwegian** (wajib menampilkan dialog/banner peringatan risiko beban jika volume/CTL saat ini di bawah ambang aman), **Daniels / VDOT**, **Base-building**.
  4. Ringkasan Program (fase Base → Build → Peak → Taper → Recovery, preview minggu pertama) → simpan & otomatis beralih dari mode `Free` ke `Training`.
- **FR-04.2 Kalender & Detail Sesi:** Menampilkan kalender mingguan/bulanan dengan status sesi (`Selesai`, `Terjadwal`, `Digeser`, `Dilewati`, `Perlu konfirmasi`). `Detail Sesi` lari menampilkan target pace utama & target HR pendamping, struktur segmen (mis. `3×10' @ 4:50`), catatan pribadi, serta saran pakaian berdasarkan tipe sesi (`Easy` / `Speed` / `Long`).
  - **Detail Sesi Strength (Dumbbell-Only):** Khusus sesi bertipe `strength`, `Detail Sesi` menampilkan target durasi (`30–40 mnt`), rentang HR (`60–80% LTHR`), fokus sesi, panduan intensitas (*RIR 2–3*), serta **Daftar Gerakan & Penjelasan per Workout** (kategori `Pemanasan`, `Lower Body`, `Upper Push`/`Upper Pull`, `Core`, `Pendinginan`) lengkap dengan `set × repetisi/durasi`, alat (`Dumbbell` / `Bodyweight`), waktu istirahat antar set, dan **penjelasan singkat teknik & fokus otot** untuk masing-masing gerakan.
  - **Rotasi 4 Template Workout Dumbbell-Only:** Generator merotasikan 4 template sesuai hari dan fase latihan:
    1. **Strength A — Lower Body & Upper Push (40 mnt)** *(Base/Build sesi 1)*: DB Goblet Squat, DB Romanian Deadlift (RDL), DB Reverse Lunge, Single-Leg DB Calf Raise, DB Floor Press / Push-Up, DB Overhead Shoulder Press, Dead Bug.
    2. **Strength B — Posterior Chain, Upper Pull & Core (40 mnt)** *(Base/Build sesi 2)*: Single-Leg DB RDL, DB Glute Bridge, DB Lateral Lunge / Step-Up, DB Bent-Over Row, DB Hammer Curl / Rear Delt Fly, DB Farmer's Carry, Side Plank.
    3. **Strength C — Full-Body Runner Power & Posture (35 mnt)** *(Peak)*: Light DB Squat-to-Press, DB Split Squat, Single-Arm DB Row, DB Calf Raise, Plank Shoulder Tap.
    4. **Strength D — Deload Mobility & Light Full-Body (30 mnt)** *(Deload)*: Glute Bridge, Eccentric Calf Raise, Light DB Row & Shoulder Press, Dead Bug + Hip Mobility.
- **FR-04.3 Pencocokan Aktivitas & Aturan 2 Lari/Hari:**
  - Ketika aktivitas baru masuk di hari yang memiliki sesi terencana, backend mencocokkan otomatis berdasarkan tipe & jarak/durasi. Aktivitas `Strength` dari Intervals.icu (`WeightTraining`, `Workout`, `Crossfit`, `Core`) atau impor file hanya dicocokkan ke sesi `strength` (berbasis durasi & zona HR) dan tidak merebut slot sesi lari.
  - Jika ada 2 atau lebih lari pada hari yang sama, hanya **1 aktivitas dengan skor kecocokan tertinggi** yang tertaut ke sesi; sisanya otomatis berlabel `Tambahan`.
- **FR-04.4 Hari Kosong & Auto-Shift + Undo:**
  - Jika hari latihan terlewat hingga hari berikutnya tanpa aktivitas, sistem menampilkan prompt `"Skip atau belum tercatat?"` (pilihan: *Skip sesi*, *Geser jadwal*, atau *Belum sinkron / Abaikan*).
  - Pergeseran jadwal (auto-shift) **langsung diterapkan** agar tidak bentrok dengan aturan keamanan (tidak menumpuk 2 sesi intensitas tinggi berurutan) dan **wajib menyediakan tombol `Batalkan (Undo)`** untuk mengembalikan jadwal sebelum pergeseran.
- **FR-04.5 Mode Jeda & Riwayat Race:** Sheet Mode Jeda untuk membekukan plan sementara (alasan + durasi), serta daftar riwayat race beserta hasil & progres menuju race berikutnya.
- **FR-04.6 Hapus / Batalkan Plan (Kembali ke Mode `Free`):**
  - Pengguna dapat menghapus/membatalkan Training Block yang sedang berjalan (berlaku pada Mode `Training`, `Recovery`, maupun `Jeda`) melalui menu pengaturan/overflow (`⋮`) pada header Tab `Plan`.
  - Wajib menampilkan **dialog konfirmasi eksplisit** (judul mis. *"Hapus rencana latihan?"*, tombol aksi destruktif merah + tombol `Batal`) yang menjelaskan bahwa jadwal latihan mendatang dihentikan dan mode aplikasi kembali ke `Free`, sedangkan **seluruh aktivitas lari yang sudah tercatat di riwayat tetap aman dan tidak terhapus**.
  - Menggunakan pendekatan **soft-cancel**: aktivitas lari masa lalu yang sempat tertaut (`linked`) ke sesi pada plan tersebut tetap mempertahankan judul & label sesi historisnya; block yang dibatalkan **disembunyikan** dari daftar `Riwayat Race`.
  - Jika pembatalan dilakukan saat **Mode Jeda**, periode jeda aktif otomatis berakhir agar aplikasi langsung beralih ke Mode `Free`.

**Acceptance Criteria `FR-04`:**
- Memilih metodologi `Norwegian` saat volume mingguan pengguna < ambang aman memunculkan peringatan eksplisit yang harus dikonfirmasi sebelum lanjut.
- Setiap kali auto-shift terjadi, menekan `Batalkan` mengembalikan tanggal seluruh sesi ke kondisi tepat sebelum pergeseran.
- Setelah konfirmasi penghapusan plan, `Beranda` dan `Plan` langsung menampilkan Mode `Free` (`dailySuggestion` + target mingguan di Beranda, CTA Wizard Block di Plan), tanpa menghapus riwayat aktivitas maupun mengubah label sesi historis yang sudah tertaut.
- Jika plan dihapus saat Mode `Jeda`, periode jeda aktif otomatis ditutup, dan block yang dibatalkan tidak muncul pada daftar `Riwayat Race`.
- Saat `includeStrength` aktif, generator menjadwalkan maksimal 2 sesi `strength` per minggu pada fase Base/Build/Peak, 1 sesi ringan pada minggu Deload, dan 0 sesi pada Taper/Recovery sambil selalu menyisakan minimal 1 hari `rest` penuh.
- Halaman `Detail Sesi` untuk sesi `strength` menampilkan daftar gerakan dumbbell-only (Lower + Upper + Core) beserta `set × repetisi/durasi`, alat, dan penjelasan teknik masing-masing workout.
- Plan tidak pernah mencoba mengirim workout ke smartwatch Huawei.

---

### `FR-05` Tab Performa
- **FR-05.1 Kurva Kebugaran (`CTL` / `ATL` / `TSB`):** Grafik garis dengan pita `Zona Optimal` yang dapat digeser rentang waktunya (`4M`, `3B`, `6B`, `1T`), menampilkan nilai hari ini dan status (`Segar`, `Optimal`, `Lelah`).
- **FR-05.2 Volume & Distribusi Intensitas:** Grafik tren volume mingguan (km & durasi) serta grafik distribusi intensitas 5 zona mingguan (Easy vs Threshold vs High Intensity).
- **FR-05.3 Pace pada HR Sama (`Efficiency Factor`):** Grafik tren kecepatan aerobik pada rentang HR yang setara (diambil dari lari Easy/Moderate minimal 30 menit yang memiliki data HR) untuk menunjukkan peningkatan kebugaran aerobik.
- **FR-05.4 Rekor PB:** Daftar PB terdeteksi otomatis dari riwayat lari (`1K`, `5K`, `10K`, `Half Marathon`, `Marathon`) beserta tanggal pencapaian dan tautan ke `Detail Activity` terkait.

**Acceptance Criteria `FR-05`:**
- Saat filter rentang waktu diubah atau user mengganti `Zone Model` di Profil, seluruh grafik di `Performa` mencerminkan hasil perhitungan ulang terbaru.

---

### `FR-06` Tab Profil, Zone Model & Gear
- **FR-06.1 Koneksi & Sinkronisasi:** Menampilkan status koneksi Intervals.icu, waktu sinkronisasi terakhir, tombol sinkronisasi manual, serta akses menu **Impor File Riwayat** (`.fit`/`.tcx`/`.gpx`/`.zip`).
- **FR-06.2 Zone Model & Input Threshold:**
  - Layar Onboarding maupun pengaturan Zona di Profil memisahkan input menjadi **dua blok independen**:
    1. **Ambang Dasar Pelari *(selalu tampil, independen dari model zona aktif)*:** Input **`LTHR`** (bpm), **`HR Max`** (bpm), dan **`Threshold Pace`** (`mm:ss /km`, opsional saat onboarding; digunakan untuk kalkulasi beban `rTSS`, saran pace harian, target pace Plan, serta fallback zona saat data HR kosong/coverage `< 50%`). Dengan pemisahan ini, pengguna tetap dapat memakai `HR Zones / % LTHR` sekaligus mengisi atau memperbarui `Threshold Pace` tanpa harus berpindah model zona.
    2. **Model Penentu Zona Aktif (`Wizard` untuk pemula & `Advanced` untuk pemilihan manual):** **`HR Zones / % LTHR`** *(default — menggunakan **7 zona Friel penuh `Z1–Z4, Z5a–Z5c`** berbasis `LTHR` dari blok Ambang Dasar)*, serta opsi lanjutan berbasis **5 zona (`Z1–Z5`)**: **`% Threshold Pace`** *(menggunakan `Threshold Pace`)*, **`Daniels / VDOT`** *(menampilkan input tambahan `VDOT`)*, dan **`Berbasis Event`** *(menampilkan input tambahan `Jarak Race` & `Target Waktu`)*.
  - Menyimpan perubahan nilai ambang atau model zona memicu **recalculation seluruh zona & load** di backend.
  - Saat data HR kosong atau coverage HR tidak memadai (`< 50%`), perhitungan zona otomatis fallback ke zona pace dengan badge `Perkiraan` (sesuai `FR-03`).
- **FR-06.3 Gear (Sepatu & Pakaian):**
  - Tambah/edit/arsipkan sepatu (nama, jarak maksimal target, odometer otomatis terakumulasi dari lari yang tertaut, pilihan sepatu default).
  - Tambah/edit item pakaian dengan tag kategori sesi (`Easy`, `Speed`, `Long`) untuk menyuplai saran pakaian pada `Detail Sesi` dan `Beranda`.
- **FR-06.4 Preferensi Aplikasi:** Toggle tema **Dark (default)** / **Light** dan pengaturan visibilitas/urutan tile Beranda.

**Acceptance Criteria `FR-06`:**
- Mengubah `LTHR` atau `Threshold Pace` di Profil memicu recalculation metrik di backend dan memperbarui distribusi zona serta skor `CTL`/`ATL` pada seluruh tab setelah sinkronisasi selesai.
- Input `Threshold Pace` tetap dapat diakses, divalidasi, dan disimpan saat model zona aktif adalah `HR Zones / % LTHR`.

---

### `FR-07` Fase 2 — Web Companion (Vue 3)
- Berjalan di atas REST API backend yang sama tanpa menduplikasi rumus metrik di sisi klien.
- Menyediakan tampilan layar lebar ala Intervals.icu: kalender latihan tahunan/bulanan dengan ringkasan beban mingguan, tabel seluruh aktivitas dengan sortir & filter kolom metrik, serta inspeksi grafik time-series resolusi penuh 1 detik dengan fitur zoom dan seleksi interval (*brush*).

---

## 7. Non-Functional Requirements (NFR)

| Kategori | Spesifikasi Target |
|---|---|
| **Performa Mobile** | Cold launch ke tampilan data cache lokal < 300 ms; scrolling daftar ratusan aktivitas & interaksi *scrubber* grafik berjalan stabil pada 60fps (di perangkat referensi Samsung Galaxy S25 FE / Android 10+). |
| **Efisiensi Payload** | Endpoint `GET /home/summary` mengembalikan ringkasan beranda dalam 1 request (< 30 KB); stream grafik mobile dikirim ter-downsample (~400–600 titik, < 40 KB) sementara stream penuh resolusi 1 detik tersimpan terkompresi gzip di Object Storage. |
| **Offline Resilience** | Seluruh halaman utama (`Beranda`, daftar aktivitas, `Plan`, `Performa`, `Detail Activity` yang sudah pernah dibuka) tetap dapat dibaca penuh saat offline dari cache SQLite lokal. |
| **Keamanan & Privasi** | Komunikasi wajib HTTPS/TLS; token/API key Intervals.icu dienkripsi `AES-256-GCM` di database; refresh token disimpan di penyimpanan aman OS (`Keystore`); pengguna dapat mengunduh ekspor datanya dan menghapus akun beserta seluruh data kesehatannya secara permanen. |
| **Aksesibilitas & Visual** | Mengikuti token warna & tipografi `Plus Jakarta Sans` (`tabular-nums`) dari [style_tile.html](file:///Users/gallangsadewa/Documents/anti%20gravity%20project/running%20track/style_tile.html); level dampak dan status **tidak pernah** bergantung pada warna saja (wajib disertai ikon/teks); menghormati pengaturan OS *Reduce Motion*. |
| **Reliabilitas & Anggaran Awal** | Arsitektur backend *event-driven / webhook-first* agar kompatibel dengan hosting **Tier 1 (\$0/bln)** tanpa menguras kuota DB *scale-to-zero*, namun siap dipindahkan ke VPS Docker/Railway Hobby dalam < 30 menit melalui container image standar. |

---

## 8. Rencana Validasi & Metrik Keberhasilan MVP

Lima asumsi utama dari tahap Design Thinking diuji langsung melalui penggunaan nyata (pemakaian pribadi dan 3–10 pelari komunitas) pada Fase 1:

| # | Hipotesis yang Divalidasi | Indikator Keberhasilan di MVP |
|---|---|---|
| **V1** | Pelari membuka Running Track **setelah lari**, bukan sebelum/saat lari. | ≥ 80% sesi buka aplikasi terjadi dalam 2 jam setelah aktivitas masuk atau di malam hari saat evaluasi, bukan menjelang jam lari. |
| **V2** | Level dampak & verdict **dipercaya dan dipahami**. | Pengguna konsisten menilai level dampak (`Ringan`–`Sangat Berat`) sesuai rasa capek subjektif (RPE), dan interaksi chip `"Kenapa?"` memperjelas alasan tanpa memunculkan kebingungan. |
| **V3** | **Threshold** sebagai default diterima pelari dengan tujuan jarak berbeda. | Mayoritas pelari uji tetap mempertahankan atau merasa terbantu oleh rekomendasi default `Threshold` di Wizard Block. |
| **V4** | **Pergeseran rencana otomatis** tidak membingungkan. | Tingkat penggunaan tombol `Batalkan (Undo)` rendah (< 20% kasus auto-shift) dan pengguna memahami perubahan jadwal di kalender. |
| **V5** | Pengguna mau mengisi **Gear & tag pakaian**. | Setidaknya 1 sepatu aktif + tag pakaian terisi sejak minggu pertama dan dirasa relevan oleh pelari uji pada kartu `Detail Sesi`. |
