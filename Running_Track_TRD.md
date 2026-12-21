# Running Track – Technical Requirements Document (TRD)

| | |
|---|---|
| **Versi** | 1.1 |
| **Tanggal** | 5 Desember 2026 |
| **Status** | Revisi Minor v1.1 — Penyelarasan Kontrak Hi-Fi Wave 1 (Additive / Non-Breaking) |
| **Dokumen Terkait** | [Running_Track_PRD.md](file:///Users/gallangsadewa/Documents/anti%20gravity%20project/running%20track/Running_Track_PRD.md), [Running_Track_UIUX_Document.md](file:///Users/gallangsadewa/Documents/anti%20gravity%20project/running%20track/Running_Track_UIUX_Document.md), [style_tile.html](file:///Users/gallangsadewa/Documents/anti%20gravity%20project/running%20track/style_tile.html), [Running Track – Wireframe (wave0 components).figcraft](file:///Users/gallangsadewa/Documents/anti%20gravity%20project/running%20track/Running%20Track%20%E2%80%93%20Wireframe%20%28wave0%20components%29.figcraft) (`Hi-Fi – Wave 1`) |

---

## Daftar Isi
1. [Arsitektur Sistem & Tech Stack](#1-arsitektur-sistem--tech-stack)
2. [Integrasi Data & Ingestion Pipeline](#2-integrasi-data--ingestion-pipeline)
3. [Spesifikasi Metrics Engine](#3-spesifikasi-metrics-engine)
4. [Spesifikasi Rule-Based Impact & Verdict Engine](#4-spesifikasi-rule-based-impact--verdict-engine)
5. [Spesifikasi Plan, Training Block & Auto-Shift Engine](#5-spesifikasi-plan-training-block--auto-shift-engine)
6. [Skema Database PostgreSQL & Object Storage](#6-skema-database-postgresql--object-storage)
7. [Kontrak REST API (`/api/v1`)](#7-kontrak-rest-api-apiv1)
8. [Arsitektur Mobile Flutter (Fase 1) & Web Vue 3 (Fase 2)](#8-arsitektur-mobile-flutter-fase-1--web-vue-3-fase-2)
9. [Keamanan, Privasi & Kepatuhan Data Kesehatan](#9-keamanan-privasi--kepatuhan-data-kesehatan)
10. [Infrastruktur, Hosting Bertahap & Strategi Testing](#10-infrastruktur-hosting-bertahap--strategi-testing)
11. [Rencana Milestone Implementasi Fase 1 (MVP Android)](#11-rencana-milestone-implementasi-fase-1-mvp-android)

---

## 1. Arsitektur Sistem & Tech Stack

Sistem mengusung arsitektur **Thin Clients + Backend Modular Monolith** sehingga seluruh logika domain olahraga (*Metrics Engine*, *Impact Engine*, *Plan Engine*) berada di satu codebase TypeScript terpusat. Klien Mobile (Flutter) maupun Web Fase 2 (Vue 3) mengonsumsi kontrak REST API OpenAPI 3.1 yang sama tanpa menduplikasi rumus perhitungan.

```mermaid
flowchart TB
  subgraph Watch["Ekosistem Smartwatch"]
    W["Huawei Watch Fit 4"] -->|"BLE Otomatis"| HH["Huawei Health App"]
    HH -->|"Health Service Kit Webhook"| INT["Intervals.icu Cloud"]
    FILE["Ekspor Manual (.FIT / .TCX / .GPX / .ZIP)"]
  end

  subgraph BE["Backend Modular Monolith (NestJS + Fastify + TypeScript)"]
    ING["Module: Ingestion & DataProvider"]
    MET["Module: Metrics Engine (Pure TS)"]
    IMP["Module: Impact & Verdict Engine"]
    PLN["Module: Plan & Auto-Shift Engine"]
    API["REST API + OpenAPI 3.1 + Auth"]
    ING --> MET --> IMP --> PLN
    API <--> ING & MET & IMP & PLN
  end

  subgraph Data["Data & Storage Layer"]
    DB[("PostgreSQL (Neon Free -> VPS)")]
    R2[("Cloudflare R2 (Gzipped Streams)")]
  end

  subgraph Clients["Aplikasi Klien"]
    MOB["Fase 1: Mobile App (Flutter + Drift SQLite)"]
    WEB["Fase 2: Web Companion (Vue 3 + ECharts + MapLibre)"]
  end

  INT -->|"REST API & Webhook"| ING
  FILE -->|"Multipart Upload"| ING
  ING <--> R2
  BE <--> DB
  API <-->|"HTTPS JSON"| MOB
  API <-->|"HTTPS JSON"| WEB
```

### 1.1 Ringkasan Tech Stack

| Layer | Teknologi Pilihan | Justifikasi Teknis |
|---|---|---|
| **Mobile App (Fase 1)** | **Flutter (Dart)** | Kompilasi AOT ARM + renderer Impeller 60–120fps untuk grafik custom, satu codebase siap Android (utama: Samsung S25 FE) & iOS (Fase 1.5). |
| **State & Cache Mobile** | **Riverpod + Drift (SQLite)** | DI & reactive state bersih; Drift memberi offline cache terketik (*type-safe*) agar cold launch instan (< 300 ms). |
| **Grafik & Peta Mobile** | **`CustomPainter` (Canvas) + `maplibre_gl`** | Kontrol piksel penuh untuk grafik Pace+HR+Elevasi dengan *scrubber* 60–120fps tersinkron ke marker peta & `HapticFeedback`. |
| **Web App (Fase 2)** | **Vue 3 + TypeScript + Vite + Apache ECharts + MapLibre GL JS** | HTML/DOM asli untuk tabel padat ala Intervals.icu, zoom/brush grafik resolusi penuh, 1 bahasa TS dengan backend. |
| **Backend Framework** | **NestJS (Fastify adapter) + TypeScript** | Modular Monolith teruji (pola Module/DI mirip Angular), performa HTTP tinggi via Fastify, `@nestjs/swagger` untuk OpenAPI 3.1 auto-codegen. |
| **ORM & Validasi** | **Drizzle ORM + Zod** | Schema SQL eksplisit, performa query ringan tanpa overhead berat (penting untuk RAM kecil Tier 1), migrasi SQL bersih. |
| **Database Utama** | **PostgreSQL 16** | Mendukung relasi ketat (`training_blocks`, `planned_sessions`) sekaligus kolom `JSONB` untuk `zone_seconds` dan `impact_analysis`. |
| **Stream Storage** | **Cloudflare R2** | Penyimpanan time-series mentah per detik terkompresi gzip (`~30–60 KB/lari`), gratis hingga 10 GB dan \$0 biaya egress. |

### 1.2 Struktur Repository yang Disarankan

```text
running-track/
├── backend/                  # NestJS Modular Monolith (TypeScript)
│   ├── src/
│   │   ├── modules/
│   │   │   ├── auth/         # Email/Pass, Google Sign-In, JWT & Refresh
│   │   │   ├── integrations/ # DataProvider adapters (Intervals, FileImport)
│   │   │   ├── metrics/      # Pure TS: Zone, GAP, rTSS, CTL/ATL, HR Drift, PB
│   │   │   ├── impact/       # Pure TS: Rule-based Verdict & factors "Kenapa?"
│   │   │   ├── plan/         # Block generator, Auto-match, Auto-shift & Undo
│   │   │   ├── activities/   # CRUD aktivitas, stream R2, LTTB downsampling
│   │   │   ├── wellness/     # Daily CTL/ATL/TSB, Recovery Time, Readiness
│   │   │   └── gear/         # Sepatu (odometer) & pakaian
│   │   └── common/           # Enkripsi AES-256-GCM, OpenAPI, guards, logging
│   ├── drizzle/              # Migrasi SQL & schema definisi tabel
│   └── Dockerfile            # Portabel untuk Tier 1 (Fly/Railway) & Tier 2 (VPS)
├── mobile/                   # Flutter App (Fase 1 Android)
│   ├── lib/
│   │   ├── core/             # ThemeData (style_tile tokens), Dio client, Drift DB
│   │   ├── generated/        # Dart API client hasil codegen OpenAPI
│   │   └── features/         # onboarding, home, activity_detail, plan, performance, profile
├── web/                      # Vue 3 + Vite + ECharts (Fase 2)
└── docs/                     # PRD, TRD, UI/UX, Style Tile
```

---

## 2. Integrasi Data & Ingestion Pipeline

### 2.1 Pola Adapter `DataProvider`

Seluruh sumber data eksternal dibungkus di balik antarmuka `DataProvider` agar sistem tidak terikat mati pada satu vendor:

```typescript
export interface RawActivityPayload {
  externalId: string;
  source: 'intervals_icu' | 'file_import' | 'health_connect' | 'huawei_direct';
  startedAt: Date;
  elapsedSec: number;
  movingSec: number;
  distanceM: number;
  elevationGainM?: number;
  sportType: 'Run' | 'TrailRun' | 'VirtualRun' | 'Other';
  hasHeartRate: boolean;
  laps: RawLap[];
  streams: RawStreams; // time[], latlng[], altitude[], velocity[], heartrate[], cadence[]
}

export interface DataProvider {
  readonly providerName: string;
  fetchActivities(userId: string, range: { oldest: string; newest: string }): Promise<RawActivityPayload[]>;
  fetchWellness(userId: string, range: { oldest: string; newest: string }): Promise<RawWellnessDay[]>;
  verifyWebhook?(headers: Record<string, string>, rawBody: Buffer): boolean;
}
```

**Implementasi Aktif MVP:**
1. **`IntervalsProvider`:**
   - **Autentikasi:** Mendukung `Personal API Key` (`Authorization: Basic base64("API_KEY:" + key)`) untuk MVP Fase 1 dan `OAuth 2.0 Bearer` untuk Fase 1.5+.
   - **Endpoint yang Dikonsumsi (`https://intervals.icu/api/v1`):**
     - `GET /athlete/{id}/activities?oldest=YYYY-MM-DD&newest=YYYY-MM-DD` (daftar ringkasan + deteksi sumber aktivitas).
     - `GET /activity/{activityId}/streams` (stream per detik: `time`, `latlng`, `altitude`, `velocity_smooth`, `heartrate`, `cadence`).
     - `GET /athlete/{id}/wellness?oldest=YYYY-MM-DD&newest=YYYY-MM-DD` (`restingHR`, `sleepSecs`, `sleepScore`, `vo2max`, `hrv` opsional).
   - **Penanganan Pembatasan Strava:** Bila payload aktivitas dari Intervals.icu bertanda sumber `STRAVA` (atau ditolak/kosong akibat API Terms Strava), provider menandai catatan sinkron dengan status `STRAVA_RESTRICTED` sehingga UI memunculkan panduan agar pengguna menautkan **Huawei Health langsung ke Intervals.icu**.
   - **Rate-Limit Guard:** Exponential backoff untuk respons HTTP `429` dengan batas permintaan paralel maksimal 3 stream/detik saat impor riwayat.
2. **`FileImportProvider`:**
   - Mendukung upload `.fit` (`@garmin/fitsdk`), `.tcx` (XML parser), `.gpx` (XML parser), serta arsip `.zip` berisi ratusan file ekspor lama (> 1 tahun batas API Huawei).
3. **Hook Masa Depan (Belum Diaktifkan di MVP):**
   - `HealthConnectProvider` (membaca aktivitas lokal dari Android Health Connect bila pengguna memakai JoyoFit).
   - `HuaweiHealthKitProvider` (jalur langsung `health-api.cloud.huawei.com` bila suatu saat mendaftar akun Huawei Enterprise).

### 2.2 Deduplikasi & Pipeline Sinkronisasi

- **Aturan Deduplikasi:**
  1. Kecocokan eksak pada pasangan unik `(user_id, external_source, external_id)`.
  2. Kecocokan *fuzzy* lintas sumber (mis. file `.fit` manual yang ternyata sudah masuk lewat Intervals.icu): jika selisih `abs(started_at_a - started_at_b) <= 60 detik` **dan** `abs(distance_a - distance_b) / distance_a <= 0.02`, aktivitas dianggap sama dan di-skip (atau diperkaya stream-nya jika yang lama tidak punya HR/GPS).
- **Impor Riwayat Massal Saat Onboarding:**
  - Dipecah per batch **30 hari** / maksimal **20 aktivitas** per pemrosesan dan dicatat di tabel `sync_jobs` (`total_found`, `processed_count`, `status`) agar tidak melebihi batas memori container Tier 1 (256–512 MB RAM) maupun memicu timeout HTTP.
- **Alur Sinkronisasi Pasca-Lari:**

```mermaid
sequenceDiagram
  autonumber
  participant W as Watch Fit 4 & Huawei Health
  participant INT as Intervals.icu
  participant BE as NestJS Backend
  participant R2 as Cloudflare R2 & PostgreSQL
  participant APP as Flutter App

  W->>INT: Sync selesai lari via Health Service Kit
  INT->>BE: POST /api/v1/webhooks/intervals - event ACTIVITY_UPLOADED
  BE-->>INT: 200 OK setelah validasi secret header
  BE->>INT: GET activity detail, streams, & wellness hari ini
  BE->>BE: Normalisasi 1 dtk, Metrics Engine, Impact & Plan Auto-Match
  BE->>R2: Simpan stream gzip ke R2 & ringkasan ke PostgreSQL

  Note over APP,BE: Tanpa FCM di MVP - sync otomatis saat app dibuka atau pull-to-refresh
  APP->>BE: GET /api/v1/home/summary & delta sync
  BE-->>APP: 4 tile + tile mode + aktivitas terbaru + verdict dampak
```

---

## 3. Spesifikasi Metrics Engine

Seluruh modul di `backend/src/modules/metrics` ditulis sebagai **fungsi murni TypeScript** tanpa ketergantungan database/network agar dapat diuji 100% dengan unit test deterministik.

### 3.1 Normalisasi Stream Huawei & Kompresi

Jam Huawei umumnya merekam GPS/kecepatan setiap 1 detik tetapi **HR setiap ~5 detik**. Pipeline normalisasi memproses stream mentah dengan urutan berikut:
1. **Validasi Grid Waktu `time[]`:** Buat grid 1 detik berurutan selama segmen aktif (`0..elapsedSec`).
2. **Deteksi Auto-Pause:** Segmen dengan kecepatan `< 0.5 m/s` (`~33:20 /km`) ditandai sebagai non-moving sehingga tidak merusak rata-rata pace & HR drift.
3. **Interpolasi Linear HR:** Isi celah HR 5-detik ke grid 1-detik secara linear. Jika terjadi jeda sinyal (*gap*) `> 30 detik`, biarkan nilai menjadi `null` (jangan diinterpolasi agar tidak memalsukan grafik).
4. **Smoothing Pace:** Terapkan *rolling median window* 5 detik lalu *Exponential Moving Average* ($\alpha = 0.25$) pada `velocity_smooth` untuk meredam lonjakan GPS di tikungan/gedung tinggi.
5. **Penyimpanan Resolusi Penuh & Downsampling:**
   - **Full resolution (1 detik):** Simpan dalam format columnar JSON terkompresi gzip (`streams/{userId}/{activityId}.json.gz`) ke Cloudflare R2 (~30–60 KB per lari 1 jam).
   - **Mobile payload:** Jalankan algoritma **LTTB (Largest-Triangle-Three-Buckets)** pada stream `pace`, `hr`, dan `altitude` untuk menurunkan jumlah titik ke **450 titik** (~20 KB JSON) sebelum dikirim ke Flutter.

### 3.2 Empat Model Zona (7 Zona Friel `% LTHR` & 5 Zona Berbasis Pace `Z1`–`Z5`)

Model zona default sistem adalah **`HR Zones / % LTHR` (`hr_zones`, Friel 7-zona `% LTHR`)**, sementara model berbasis pace (`% Threshold Pace`, `Daniels / VDOT`, `Event-based`) memakai 5 zona standar (`Z1`–`Z5`) sebagai opsi lanjutan sekaligus jalur fallback otomatis bila data HR tidak tersedia atau kurang memadai. Jika pengguna mengubah model/threshold di Profil, seluruh metrik zona & load dihitung ulang.

1. **`HR Zones / % LTHR` (`hr_zones` — Default, 7 Zona Friel Penuh):**
   - Untuk metode `friel_lthr` (default), zona HR dibagi menjadi **7 zona Friel**:
     - `z1` (**Pemulihan**): `< 85% LTHR` (`0 .. round(0.85 * LTHR) - 1`)
     - `z2` (**Aerobik**): `85–89% LTHR` (`round(0.85 * LTHR) .. round(0.90 * LTHR) - 1`)
     - `z3` (**Tempo**): `90–94% LTHR` (`round(0.90 * LTHR) .. round(0.95 * LTHR) - 1`)
     - `z4` (**Sub-Threshold**): `95–99% LTHR` (`round(0.95 * LTHR) .. round(1.00 * LTHR) - 1`)
     - `z5a` (**Super-Threshold**): `100–102% LTHR` (`round(1.00 * LTHR) .. round(1.03 * LTHR) - 1`)
     - `z5b` (**VO2 Max**): `103–106% LTHR` (`round(1.03 * LTHR) .. round(1.07 * LTHR) - 1`)
     - `z5c` (**Anaerobik**): `≥ 107% LTHR` (`round(1.07 * LTHR) .. null`)
   - Metode opsional `karvonen_hrr` (Karvonen `% HRR` memakai `HRmax` & `Resting HR`) tetap memakai 5 zona (`Z1`–`Z5`).
   - **Struktur Agregat & Non-Breaking (`zone_seconds`):** Pada Friel 7-zona, `activities.zone_seconds` menyimpan `z1`, `z2`, `z3`, `z4`, agregat `z5 = z5a + z5b + z5c`, serta sub-key opsional **`z5a`, `z5b`, `z5c`** (dalam detik) sehingga `Impact Engine`, `Recovery Time`, `runTypeLabel`, grafik `Performa`, dan bar 1 baris tetap kompatibel tanpa breaking change.
   - **Aturan Fallback ke Zona Pace:** Jika data HR kosong atau **coverage HR valid `< 50%`** durasi aktif sesi, Metrics Engine otomatis melakukan fallback ke 5 zona pace (`z1..z5`, tanpa `z5a..z5c`) dengan menetapkan **`usedPaceFallback = true` → `isEstimated = true` (`is_estimated = true`)**, dan UI wajib menampilkan chip `Perkiraan`.
2. **`% Threshold Pace` *(Opsi Lanjutan)*:** Berbasis kecepatan ambang laktat ($v_T = 1000 / \text{threshold\_pace\_sec}$ dalam m/s):
   - `Z1` (Santai sekali): $< 78\% \, v_T$
   - `Z2` (Santai / Easy): $78\% - 87\% \, v_T$
   - `Z3` (Sedang / Tempo): $87\% - 95\% \, v_T$
   - `Z4` (Threshold): $95\% - 103\% \, v_T$
   - `Z5` (VO2max / Sangat keras): $> 103\% \, v_T$
3. **`Daniels / VDOT` *(Opsi Lanjutan)*:** Dari input waktu race atau threshold, hitung `VDOT` melalui persamaan Daniels–Gilbert lalu petakan zona ke pace E (`Z1`–`Z2`), M (`Z3`), T (`Z4`), dan I/R (`Z5`).
4. **`Event-based` *(Opsi Lanjutan)*:** Konversi waktu target event (5K/10K/HM/FM) menjadi kecepatan ekuivalen 10K/threshold menggunakan rumus Riegel:
   $$T_2 = T_1 \times \left(\frac{D_2}{D_1}\right)^{1.06}$$
   lalu turunkan ambang `Z1`–`Z5` berdasarkan persentase kecepatan ekuivalen tersebut.

### 3.3 Rumus Metrik Utama

- **GAP (Grade Adjusted Pace) & NGP (Normalized Graded Pace):**
  Hitung gradien $g_t = \Delta \text{elev}_t / \Delta \text{dist}_t$ (dibatasi pada rentang $-0.45 \le g \le 0.45$ dan di-smooth agar noise elevasi GPS tidak memicu spike). Terapkan polinomial biaya energi **Minetti** (2002):
  $$C(g) = 155.4 g^5 - 30.4 g^4 - 43.3 g^3 + 46.3 g^2 + 19.5 g + 3.6$$
  Faktor penyesuaian pace pada gradien $g$ adalah $f(g) = C(g) / C(0)$, dengan $C(0) = 3.6$. Kecepatan terkompensasi: $v_{\text{GAP}, t} = v_t \times f(g_t)$. **NGP** dihitung menggunakan rata-rata *4th-power* (mirip Normalized Power) atas *rolling average 30 detik* kecepatan GAP.

- **Training Load (`rTSS` Utama & `hrTSS` Pendamping):**
  - **rTSS (berbasis pace):**
    $$\text{IF}_{\text{pace}} = \frac{\text{NGP}}{v_T}, \qquad \text{rTSS} = \frac{t_{\text{moving}} \times \text{NGP} \times \text{IF}_{\text{pace}}}{v_T \times 3600} \times 100 = \frac{t_{\text{moving}}}{36} \times \text{IF}_{\text{pace}}^2$$
  - **hrTSS / Banister TRIMP (pendamping, bila ada HR):**
    $$\text{TRIMP} = \sum_{t} \frac{1}{60} \cdot \Delta\text{HR}_r(t) \cdot 0.64 \, e^{k \cdot \Delta\text{HR}_r(t)}, \quad \Delta\text{HR}_r = \frac{\text{HR}_t - \text{RHR}}{\text{HR}_{\max} - \text{RHR}}$$
    dengan $k = 1.92$ (pria) / $1.67$ (wanita/default netral $1.80$ jika belum diset), lalu dinormalisasi ke skala 100 pada 1 jam `LTHR`.
  - **Fallback Tanpa HR / Coverage HR `< 50%`:** Gunakan `rTSS` murni dan fallback zona pace (`usedPaceFallback = true` → `isEstimated = true` / `is_estimated = true`; UI wajib menampilkan chip `Perkiraan`).

- **Kurva Fitness (`CTL`), Fatigue (`ATL`), dan Form (`TSB`):**
  Dihitung harian (termasuk hari istirahat dengan $\text{Load}_d = 0$):
  $$\text{CTL}_d = \text{CTL}_{d-1} + \frac{\text{Load}_d - \text{CTL}_{d-1}}{42}, \qquad \text{ATL}_d = \text{ATL}_{d-1} + \frac{\text{Load}_d - \text{ATL}_{d-1}}{7}, \qquad \text{TSB}_d = \text{CTL}_{d-1} - \text{ATL}_{d-1}$$

- **HR Drift / Aerobic Decoupling (`%`) & Efficiency Factor (`EF`):**
  Hanya dihitung jika durasi moving $\ge 25$ menit dan data HR valid $\ge 90\%$ durasi. Abaikan 10 menit pertama (pemanasan), bagi sisa durasi menjadi paruh pertama ($P_1$) dan paruh kedua ($P_2$):
  $$\text{EF}_k = \frac{\text{NGP}_k \text{ (m/menit)}}{\text{AvgHR}_k \text{ (bpm)}}, \qquad \text{HR Drift (\%)} = \frac{\text{EF}_1 - \text{EF}_2}{\text{EF}_1} \times 100$$
  Untuk grafik *"Pace pada HR sama"* di tab `Performa`, catat nilai `EF` keseluruhan hanya untuk lari aerobik (`Z2–Z3` dominan, durasi $\ge 30$ menit).

- **Deteksi Personal Best (PB):**
  Saat aktivitas baru masuk, jalankan *two-pointer sliding window* di atas stream `distance` dan `time` resolusi 1 detik untuk mencari waktu tempuh tercepat pada bucket `1000 m`, `5000 m`, `10000 m`, `21097.5 m`, dan `42195 m`. Jika lebih cepat dari rekor aktif pengguna, update tabel `personal_bests` dan tandai `pb_badges[]` pada aktivitas tersebut.

- **Recovery Time (Jam):**
  Dihitung sesaat setelah aktivitas selesai:
  $$\text{BaseHours} = \min\left(72,\; 6 + 0.35 \times \text{Load} + 0.25 \times t_{\text{Z4+Z5 (mnt)}} + \max(0,\; (\text{HRDrift} - 5) \times 1.5)\right)$$
  Jika tersedia `SleepScore` hari berikutnya ($\ge 80$: kurangi sisa jam 10%; $< 60$: tambah sisa jam 15%), lalu nilai meluruh linear 1 jam per jam berlalu hingga menyentuh `0`.

- **Readiness Score (`0–100`):**
  - Komponen Form (`TSB`): $S_{\text{TSB}} = \text{clamp}(50 + \text{TSB} \times 1.6,\; 0,\; 100)$ (bobot **40%**).
  - Komponen Tidur: $S_{\text{Sleep}} = \text{SleepScore}$ (bobot **30%**).
  - Komponen Resting HR: hitung selisih $\Delta\text{RHR} = \text{RHR}_{\text{hari ini}} - \text{median RHR}_{14\text{ hari}}$; $S_{\text{RHR}} = \text{clamp}(85 - \Delta\text{RHR} \times 6,\; 0,\; 100)$ (bobot **30%**).
  - **Redistribusi Bobot Jika Wellness Kosong:** Jika Sleep atau RHR belum masuk dari Huawei Health, bobot dialihkan proporsional ke `TSB` + penalti `RecoveryTime > 24 jam`.
  - **Kategori Status:** `Optimal` ($\ge 75$), `Cukup` (`50–74`), `Perlu pulih` (`< 50`).

---

## 4. Spesifikasi Rule-Based Impact & Verdict Engine

Engine ini berjalan tepat setelah Metrics Engine dan menghasilkan JSON `impact_analysis` yang disimpan permanen di kolom `activities.impact_analysis` (dan ikut dihitung ulang jika pengguna mengganti Zone Model).

### 4.1 Penentuan Level Dampak
Menghitung **Impact Score** dari 3 sinyal utama: `Load` absolut sesi, rasio beban relatif `LoadRatio = Load / max(ATL, 25)`, dan proporsi durasi intensitas tinggi (`Z4 + Z5`).

| Level Dampak | Token Warna (`style_tile.html`) | Kriteria Aturan (Rule Threshold) |
|---|---|---|
| **Ringan** | `--z2` (`#5EEAD4` / `#14B8A6`) | `Load < 45` dan `LoadRatio < 0.85` dan `t_Z4+Z5 < 10 mnt` |
| **Sedang** | `--z3` (`#FDE047` / `#CA8A04`) | `Load 45–84` atau `LoadRatio 0.85–1.25` atau `t_Z4+Z5 10–25 mnt` |
| **Berat** | `--z4` (`#FB923C` / `#EA580C`) | `Load 85–129` atau `LoadRatio 1.25–1.60` atau `t_Z4+Z5 > 25 mnt` |
| **Sangat Berat** | `--z5` (`#F87171` / `#DC2626`) | `Load ≥ 130` atau `LoadRatio > 1.60` (termasuk race atau long run berat dengan HR Drift > 8%) |

### 4.2 Penentuan Verdict Sesi (Mode `Training`)
- **`Sesuai rencana`:** Aktivitas tertaut ke sesi rencana, jarak/durasi dalam toleransi $\pm 15\%$ target, dan waktu di zona target $\ge 80\%$ target sesi.
- **`Lebih keras dari target`:** Waktu di zona di atas target melebihi $+20\%$ **atau** `Load > 1.25 × planned_load` **atau** `HR Drift > 7%` pada sesi Easy.
- **`Di bawah target`:** Durasi/jarak $< 80\%$ target **atau** waktu di zona target $< 75\%$ target.
- **`Tambahan`:** Aktivitas terjadi di luar jadwal sesi, pada Mode `Free`/`Jeda`, atau merupakan lari kedua/ketiga pada hari yang sudah tertaut sesi utama.

### 4.3 Kontrak Payload JSON `impact_analysis`

```json
{
  "level": "sedang",
  "level_label": "Dampak sedang",
  "verdict": "on_plan",
  "verdict_label": "Sesuai rencana",
  "headline": "Threshold tercapai",
  "summary": "28 menit di zona threshold dari target 30 menit. HR drift +3.1%, stabil.",
  "recovery_hours": 24,
  "is_estimated": false,
  "drift_annotation": {
    "detected": true,
    "km_mark": 6.1,
    "note": "drift mulai km 6"
  },
  "factors": [
    {
      "metric": "Waktu di Z4 (Threshold)",
      "actual": "28 mnt",
      "threshold": "Target 30 mnt (±15%)",
      "status": "pass"
    },
    {
      "metric": "Training Load",
      "actual": "64 rTSS",
      "threshold": "1.15× rata-rata beban harian (ATL 55)",
      "status": "moderate"
    },
    {
      "metric": "HR Drift",
      "actual": "+3.1%",
      "threshold": "Ambang stabil < 5%",
      "status": "good"
    }
  ]
}
```

### 4.4 Aturan Deterministik `runTypeLabel` & Fallback `title`
- **Keputusan Desain:** `runTypeLabel` **dihitung dinamis secara rule-based** di backend (tidak disimpan sebagai kolom statis pada tabel `activities`) agar label tipe lari selalu sinkron apabila pengguna mengganti `Zone Model` atau nilai `Threshold Pace` dan tidak pernah menjadi data *stale*. Sementara itu, `activities.title` disimpan sebagai kolom opsional (`nullable`) dengan fallback deterministik.
- **Hierarki Penentuan `runTypeLabel`:**
  1. **Prioritas 1 (Tertaut Rencana):** Jika `matchStatus = 'linked'` ke `planned_sessions`, petakan `session_type` langsung:
     - `race` → `"Race"`, `interval` → `"Interval"`, `threshold` → `"Threshold"`, `long` → `"Long Run"`, `easy` → `"Easy"`.
  2. **Prioritas 2 (Unlinked / Extra):** Evaluasi berurutan dari `zone_seconds` ($T = z_1+z_2+z_3+z_4+z_5$), `distance_m`, `moving_sec`, `rtss`, dan variasi pace antar-lap pada `activity_laps`:
     - **`Interval`:** $T > 0$ dan ($z_5 / T \ge 0.12$ **atau** ($z_5 \ge 180\text{ dtk}$ dan koefisien variasi pace antar-lap $\ge 0.12$ pada minimal $4$ lap)).
     - **`Threshold`:** $T > 0$ dan ($(z_4 + z_5) / T \ge 0.25$ **atau** $z_4 \ge 720\text{ dtk}$ / 12 menit).
     - **`Tempo`:** $T > 0$ dan $(z_3 + z_4) / T \ge 0.45$ dengan $z_3 / T \ge 0.30$ dan $(z_3 + z_4) \ge 900\text{ dtk}$ (15 menit).
     - **`Long Run`:** `distance_m >= max(14000, 1.35 * avg_run_distance_30d)` **atau** `moving_sec >= 5400` ($\ge 90$ menit).
     - **`Recovery`:** (`distance_m <= 6000` atau `moving_sec <= 2100`) dan $T > 0$ dan $(z_1 + z_2) / T \ge 0.85$ dan `rtss < 35`.
     - **`Easy`:** Default untuk seluruh lari aerobik lainnya (termasuk saat `zone_seconds` belum tersedia atau $T = 0$).
- **Hierarki Penentuan `title`:**
  1. Gunakan `planned_sessions.title` bila `matchStatus = 'linked'` dan `activities.title` belum diubah manual oleh pengguna.
  2. Gunakan `activities.title` bila terisi dan **bukan** judul generik bawaan platform (`Morning Run`, `Afternoon Run`, `Evening Run`, `Night Run`, `Outdoor Run`, `Running`, `Lari`).
  3. **Fallback Otomatis (dengan Jarak Milestone Deterministik):** Evaluasi `distance_m` untuk mendeteksi jarak milestone umum (menoleransi sedikit selisih GPS smartwatch). Untuk rentang `5K`–`Marathon`, cukup tampilkan label jaraknya tanpa prefix tipe lari:
     - `4850 – 5300` m (`~5 km`) → `"5K"`
     - `9750 – 10400` m (`~10 km`) → `"10K"`
     - `14700 – 15500` m (`~15 km`) → `"15K"`
     - `20800 – 21700` m (`~21.1 km`) → `"Half-Marathon"`
     - `41800 – 43200` m (`~42.2 km`) → `"Marathon"`
     - `>= 45000` m (`> Marathon`) → **`Ultra <jarak 1 desimal> km`** (mis. `"Ultra 50.0 km"`).
     - **Di luar rentang milestone:** Jika `runTypeLabel === 'Long Run'`, hasilkan `"Long run"`; selain itu hasilkan `"<runTypeLabel> <jarak 1 desimal> km"` (mis. `"Tempo 8.0 km"`, `"Easy 6.0 km"`, `"Recovery 4.5 km"`).

### 4.5 Aturan Deterministik `dailySuggestion` & `weeklyTargetDistanceM` (Mode `Free`)
- **Input:** `recoveryHours` (live decayed), `readiness` (`score`, `status`), `tsb`, riwayat intensitas 48 jam terakhir, `weeklyDistanceM`, `weeklyTargetDistanceM`, `hari_dalam_minggu` (WIB), status apakah sudah ada `Long Run` pada minggu ISO berjalan, dan batas pace zona dari `resolveZoneBoundaries` (`Z2` & `Z4`).
- **Urutan Evaluasi Rule `dailySuggestion` (ambil aturan pertama yang cocok):**
  1. **`rest`:** Jika `recoveryHours >= 24` **atau** `readiness.status === 'perlu_pulih'` (`score < 50`) **atau** `tsb < -20` → saran `"Istirahat atau jalan santai 20–30 mnt"` (`type: "rest"`, `reason` menyebutkan angka `recoveryHours` / `readiness` / `tsb` pemicu).
  2. **`recovery`:** Jika `recoveryHours` berada di `12..23` jam **atau** aktivitas terakhir dalam 24–36 jam berlevel `berat` / `sangat_berat` → saran `"Recovery 4–5 km · Z1–Z2 · <paceZ1Z2>"` (`type: "recovery"`).
  3. **`threshold`:** Jika `readiness.status === 'optimal'` (`score >= 75`) **dan** `recoveryHours < 8` **dan** tidak ada sesi intensitas tinggi (`Threshold`/`Interval`/level `berat`+) dalam 48 jam terakhir **dan** sisa target mingguan $\ge 6000\text{ m}$ → saran `"Tempo / Threshold 7–9 km · Z4 · <paceZ4>"` (`type: "threshold"`).
  4. **`long`:** Jika hari berjalan adalah akhir pekan (Sabtu atau Minggu WIB) **dan** `recoveryHours < 12` **dan** `readiness.status !== 'perlu_pulih'` **dan** belum ada aktivitas `Long Run` pada minggu ISO berjalan → rentang jarak `25%–35%` dari `weeklyTargetDistanceM` (minimal `10–12 km`), saran `"Long run <min>–<max> km · Z2 · <paceZ2>"` (`type: "long"`).
  5. **`easy` *(Default)*:** Hitung kebutuhan harian dari `max(0, weeklyTargetDistanceM - weeklyDistanceM) / remainingDaysInIsoWeek`, lalu bentuk rentang `[minKm, maxKm]` di-clamp ke `5–8 km` (atau `6–8 km` jika `weeklyTargetDistanceM >= 20000` dan sisa target $\ge 6000\text{ m}$), saran `"Easy <min>–<max> km · Z2 · <paceZ2Min>–<paceZ2Max>"` (mis. `"Easy 6–8 km · Z2 · 5:50–6:20"`, `type: "easy"`).
- **Aturan `weeklyTargetDistanceM` (Mode `Free`):**
  - Jika `user_training_settings.weekly_target_distance_m` terisi (`!= null`), gunakan nilai tersebut dengan `weeklyTargetSource = 'user'`.
  - Jika `NULL`, hitung rata-rata jarak mingguan 4 minggu ISO penuh terakhir, bulatkan ke kelipatan `5000` m terdekat dengan batas bawah `15000` m (default `20000` m apabila riwayat tersedia `< 2` minggu), dengan `weeklyTargetSource = 'auto'`.

---

## 5. Spesifikasi Plan, Training Block & Auto-Shift Engine

### 5.1 Generator Training Block (6 Metodologi)
Block dibagi ke dalam 4 fase berurutan sesuai sisa minggu menuju `race_date`: **Base (~30%) → Build (~35%) → Peak (~20%) → Taper (1–2 minggu)**, lalu otomatis memicu fase **Recovery (7 hari)** setelah tanggal race.

| Metodologi | Proporsi Intensitas Mingguan | Guardrail & Karakteristik |
|---|---|---|
| **Threshold** *(Default)* | ~75% Easy (`Z1–Z2`), ~20% Threshold (`Z4`), ~5% (`Z5`/strides) | Fokus menaikkan kecepatan ambang laktat dengan beban pemulihan moderat; cocok untuk 3–5x lari/minggu. |
| **Polarized (80/20)** | ~80% Easy (`Z1–Z2`), < 5% (`Z3`), ~15–20% High (`Z4–Z5`) | Menghindari *grey zone* (`Z3`); menjaga lari mudah tetap sangat santai. |
| **Pyramidal** | ~75% `Z1–Z2`, ~15% `Z3`, ~10% `Z4–Z5` | Transisi gradual antar zona; ideal untuk pelari Half/Full Marathon. |
| **Norwegian** | ~75% `Z1–Z2`, ~25% terkontrol di `Z4` (termasuk opsi *double-threshold* bila hari latihan $\ge 5$) | **Safety Guard Wajib:** Jika volume mingguan awal `< 50 km/minggu` atau `CTL < 40`, backend mengembalikan flag `requires_risk_confirmation = true` dan mobile wajib menampilkan dialog peringatan risiko overtraining sebelum melanjutkan. |
| **Daniels / VDOT** | Distribusi fase berurutan (E/R → I → T/M) berbasis tabel VDOT | Setiap sesi menyertakan target pace persis dari VDOT user (`E`, `M`, `T`, `I`, `R`). |
| **Base-building** | ~90% `Z1–Z2` + ~10% strides ringan | Meningkatkan volume aerobik dasar sebelum masuk blok intensitas tinggi. |

**Aturan Keamanan Beban Global (Hard Constraints):**
1. Kenaikan total durasi/jarak mingguan dibatasi maksimal **+10%** dibanding minggu sebelumnya.
2. Setiap **3–4 minggu**, generator wajib menyisipkan 1 minggu *deload/cutback* (penurunan volume **20–25%**).
3. Dilarang menempatkan 2 sesi *quality* (`Threshold`, `Interval`, `Long Run`) pada dua hari berturut-turut.

#### Jadwal & Template Workout Strength Training (Dumbbell-Only)
- **Aturan Penempatan Slot (`includeStrength !== false`):**
  - Fase `base`, `build`, `peak`: menjadwalkan **1–2× sesi `strength`** pada slot hari non-lari (`rest`), selama tetap menyisakan minimal **1 hari `rest` penuh** dalam minggu tersebut.
  - Minggu *deload*: maksimal **1× sesi `strength`** berintensitas ringan.
  - Fase `taper` & `recovery`, serta `H-1` sebelum tanggal race: **0× sesi `strength`**.
  - Sesi `strength` tidak termasuk `QUALITY_TYPES` lari, memiliki `target_distance_m = null` (tidak memengaruhi anggaran jarak lari mingguan maupun `weeklySummary.plannedDistanceKm`), dan menargetkan HR `60–80% LTHR` (RIR 2–3).
- **4 Template Workout Dumbbell-Only:**

| Template | Fase & Rotasi | Durasi | Fokus | Daftar Gerakan (Lower + Upper + Core) |
|---|---|---|---|---|
| **Strength A — Lower Body & Upper Push** | Base / Build (sesi 1) | 40 mnt | Kekuatan tungkai dasar & dorong upper body | Pemanasan Mobilitas (5'), DB Goblet Squat (`3×10`), DB Romanian Deadlift (`3×10`), DB Reverse Lunge (`3×8/kaki`), Single-Leg DB Calf Raise (`3×12/kaki`), DB Floor Press / Push-Up (`3×10–12`), DB Overhead Shoulder Press (`3×10`), Dead Bug (`2×12`), Pendinginan (5') |
| **Strength B — Posterior Chain, Upper Pull & Core** | Base / Build (sesi 2) | 40 mnt | Rantai posterior, postur punggung & stabilitas core | Pemanasan Mobilitas (5'), Single-Leg DB RDL (`3×8/kaki`), DB Glute Bridge (`3×12`), DB Lateral Lunge / Step-Up (`3×8/kaki`), DB Bent-Over Row (`3×10–12`), DB Hammer Curl / Rear Delt Fly (`2×12`), DB Farmer's Carry (`2×35"`), Side Plank (`2×30"/sisi`), Pendinginan (5') |
| **Strength C — Full-Body Runner Power & Posture** | Peak (sesi 1 & 2) | 35 mnt | Power ringan & menjaga postur tanpa DOMS berat | Pemanasan Mobilitas (5'), Light DB Squat-to-Press (`3×8`), DB Split Squat (`3×8/kaki`), Single-Arm DB Row (`3×10/sisi`), DB Calf Raise (`3×12`), Plank Shoulder Tap (`3×12`), Pendinginan (5') |
| **Strength D — Deload Mobility & Light Full-Body** | Deload (1×/minggu) | 30 mnt | Aktivasi ringan & mobilitas pinggul/pergelangan | Pemanasan Mobilitas (5'), Glute Bridge (`2×12`), Eccentric Calf Raise (`2×12`), Light DB Row & Shoulder Press (`2×10`), Dead Bug (`2×10`), Pendinginan & Hip Mobility (5') |

- **Kontrak Payload JSONB `planned_sessions.segments` (Additive untuk `Detail Sesi`):**
  Setiap elemen `PlanSessionSegment` mempertahankan field eksisting (`label`, `durationSec`, `distanceM`, `targetPaceMinSec`, `targetPaceMaxSec`, `zone`) dan diperkaya secara opsional (*additive*) untuk penjelasan masing-masing workout di halaman `Detail Sesi`:
  - `category?: 'warmup' | 'lower' | 'upper_push' | 'upper_pull' | 'core' | 'cooldown'`
  - `equipment?: 'dumbbell' | 'bodyweight'`
  - `sets?: number`
  - `reps?: string` (mis. `'10'`, `'8/kaki'`, `'30"'`)
  - `restSec?: number`
  - `description?: string` (penjelasan teknik & fokus otot gerakan)

### 5.2 Algoritma Auto-Match & Aturan 2 Lari/Hari
Saat aktivitas baru tersimpan pada tanggal $D$:
1. Ambil seluruh `planned_sessions` yang berstatus `scheduled` pada tanggal $D$ (atau $\pm 0$ hari pada mode `Training`).
2. Jika tidak ada sesi rencana atau mode bukan `Training`, tandai aktivitas sebagai `extra` (`Tambahan`).
3. **Pemisahan Tipe Sport (`Strength` vs Lari):** Aktivitas dengan `sport_type = 'Strength'` hanya dapat dipasangkan ke sesi dengan `session_type = 'strength'`, sedangkan aktivitas lari (`Run`, `TrailRun`, `VirtualRun`) hanya dapat dipasangkan ke sesi lari. Kandidat di luar pasangan tersebut otomatis menjadi `extra`.
4. Jika sudah ada aktivitas lain yang tertaut pada sesi tanggal $D$, hitung ulang skor kecocokan semua kandidat yang memenuhi syarat di tanggal $D$:
   - Untuk sesi lari: $\text{MatchScore} = 0.50 \cdot \text{DistanceFit} + 0.30 \cdot \text{DurationFit} + 0.20 \cdot \text{ZoneFit}$
   - Untuk sesi `strength`: $\text{MatchScore} = 0.70 \cdot \text{DurationFit} + 0.30 \cdot \text{ZoneFit}$
   Aktivitas dengan `MatchScore` tertinggi menjadi `linked_activity_id`, sedangkan aktivitas lainnya otomatis berstatus `extra` (`Tambahan`) dengan `impact_analysis.verdict = "extra"`.

### 5.3 Hari Kosong, Auto-Shift & Mekanisme Undo
- **Deteksi Hari Kosong:** Cron harian (dijalankan pukul `04:00 WIB`) mencari sesi berstatus `scheduled` dengan `scheduled_date < hari_ini` tanpa aktivitas tertaut, lalu mengubah statusnya menjadi `needs_confirmation` (memicu prompt *"Skip atau belum tercatat?"* di tab `Plan`).
- **Algoritma Auto-Shift:** Jika pengguna memilih untuk menggeser sesi terlewat (atau memindahkan sesi *quality* yang terlewat ke hari tersedia berikutnya):
  1. Simpan kondisi seluruh `planned_sessions` aktif saat ini sebagai snapshot JSON ke tabel `plan_revisions`.
  2. Cari slot hari kosong/Easy terdekat ke depan yang tidak melanggar aturan *no back-to-back quality sessions*. Geser sesi *quality* ke slot tersebut, ubah sesi sebelumnya menjadi `shifted`, dan sesuaikan target minggu berjalan agar beban tidak melonjak.
  3. Kembalikan `revision_id` ke mobile agar banner **"Rencana digeser · Batalkan"** tampil seketika.
- **Undo 1 Klik:** Memanggil `POST /api/v1/plan/revisions/:id/undo` memulihkan `planned_sessions` dari snapshot dalam satu transaksi database.

### 5.4 Progres Block & Aturan Deterministik `estimatedFinishSec` (Mode `Training`)
- **Perhitungan Progres Minggu & Block:**
  - `blockStartDate`: `MIN(planned_sessions.scheduled_date)` pada block aktif (fallback `DATE(training_blocks.created_at)`).
  - `totalWeeks`: $\max\left(1,\; \left\lceil \frac{\text{eventDate} - \text{blockStartDate}}{7\text{ hari}} \right\rceil\right)$.
  - `currentWeek`: $\text{clamp}\left(\left\lfloor \frac{\text{todayWib} - \text{blockStartDate}}{7\text{ hari}} \right\rfloor + 1,\; 1,\; \text{totalWeeks}\right)$.
  - `progressPct`: $\text{round}\left(\frac{\text{jumlah sesi non-rest status 'completed'}}{\text{total sesi non-rest pada block}} \times 100\right)$ dalam rentang `0..100` (fallback rasio hari berjalan jika block belum memiliki sesi non-rest).
- **Aturan Deterministik `estimatedFinishSec` (Formula Riegel):**
  Menggunakan persamaan Riegel $T_2 = T_1 \times \left(\frac{D_2}{D_1}\right)^{k}$ dengan $D_2 = \text{event\_distance\_m}$ dan eksponen standar $k = 1.06$ (khusus Marathon $D_2 \ge 42195\text{ m}$ dinaikkan ke $k = 1.07$ apabila rata-rata jarak mingguan 4 minggu terakhir $< 45000\text{ m}$):
  1. **Prioritas 1 — PB/Performa Terkini:** Cari rekor pada `personal_bests` dengan `achieved_at` $\le 90$ hari terakhir (fallback $\le 180$ hari) yang jarak bucket-nya (`5k`, `10k`, `hm`) terdekat dengan `event_distance_m` sebagai $(D_1, T_1)$, lalu proyeksikan ke $D_2$.
  2. **Prioritas 2 — `threshold_pace_sec` Pengguna:** Jika tidak ada PB yang memenuhi syarat, gunakan estimasi 10K dari threshold ($D_1 = 10000\text{ m}$, $T_1 = 10 \times 1.015 \times \text{threshold\_pace\_sec}$) lalu proyeksikan ke $D_2$.
  3. **Prioritas 3 — Median `ngp_sec` 30 Hari Terakhir:** Jika `threshold_pace_sec` kosong, ambil median `ngp_sec` dari seluruh aktivitas jarak $\ge 5000\text{ m}$ dalam 30 hari terakhir sebagai $(D_1 = 5000\text{ m},\; T_1 = 5 \times 0.90 \times \text{median\_ngp\_sec})$ (faktor `0.90` mengonversi pace latihan ke perkiraan pace race 5K), lalu proyeksikan ke $D_2$.
  4. **Fallback Kosong:** Jika tidak ada satu pun input di atas, kembalikan `estimatedFinishSec = null` (UI menyembunyikan teks estimasi finish).
- **Pembulatan Tampilan:** Untuk jarak event $\ge 10000\text{ m}$, bulatkan ke kelipatan `60` detik terdekat (format UI `J:MM`, mis. `1:55`); untuk jarak $< 10000\text{ m}$, bulatkan ke kelipatan `5` detik terdekat.

### 5.5 Pembatalan Plan (Soft-Cancel → Mode `Free`)
- **Pendekatan Transaksional (Soft-Cancel):** Ketika pengguna mengonfirmasi penghapusan/pembatalan plan lewat `DELETE /api/v1/plan/current`, jalankan satu transaksi database:
  1. Cari `training_blocks` milik user dengan `status IN ('active', 'recovery')`. Jika tidak ditemukan, kembalikan `404 Not Found`.
  2. Ubah `training_blocks.status` menjadi `'cancelled'` (tanpa melakukan hard-delete pada `training_blocks`, `planned_sessions`, maupun `plan_revisions`).
  3. Tutup seluruh baris `pause_periods` aktif (`ended_at IS NULL`) milik user yang terkait dengan `block_id` tersebut (atau jeda aktif saat block dibatalkan) dengan `ended_at = NOW()`.
  4. **Aktivitas Historis Tertaut:** Biarkan `activities.planned_session_id` dan `activities.match_status` tetap utuh agar judul serta label sesi historis pada riwayat lari masa lalu tidak berubah/hilang.
  5. Perubahan status ke `'cancelled'` otomatis membebaskan `partial unique index` (`status IN ('active', 'recovery')`), sehingga pengguna dapat langsung memulai block baru kapan saja.
- **Visibilitas Riwayat Race (`GET /api/v1/plan/races`):** Query `GET /plan/races` wajib memfilter keluar block dengan `status = 'cancelled'` (`ne(trainingBlocks.status, 'cancelled')`) sehingga plan yang dibatalkan pengguna tidak muncul di daftar Riwayat Race.

---

## 6. Skema Database PostgreSQL & Object Storage

### 6.1 Diagram Relasi Entitas (ERD)

```mermaid
erDiagram
  users ||--o{ user_integrations : "has"
  users ||--|| user_training_settings : "configures"
  users ||--o{ activities : "logs"
  users ||--o{ daily_wellness : "tracks"
  users ||--o{ training_blocks : "owns"
  users ||--o{ gears : "owns"
  users ||--o{ sync_jobs : "runs"

  activities ||--o{ activity_laps : "contains"
  activities ||--o{ personal_bests : "sets"
  activities }o--o{ gears : "uses via activity_gears"

  training_blocks ||--o{ planned_sessions : "schedules"
  training_blocks ||--o{ plan_revisions : "snapshots"
  training_blocks ||--o{ pause_periods : "freezes"
  planned_sessions |o--o| activities : "links"
```

### 6.2 Definisi Tabel Inti PostgreSQL

| Tabel | Kolom Kunci & Tipe Data | Catatan & Index Penting |
|---|---|---|
| `users` | `id (uuid PK)`, `email (unique)`, `password_hash (nullable)`, `google_sub (unique nullable)`, `name`, `created_at` | Mendukung login Email/Password maupun Google Sign-In. |
| `user_integrations` | `id (uuid PK)`, `user_id (FK)`, `provider ('intervals_icu')`, `athlete_id`, `auth_mode ('api_key' / 'oauth2')`, `encrypted_credentials (text)`, `webhook_secret`, `last_sync_at`, `status` | `encrypted_credentials` dienkripsi `AES-256-GCM`. Unique `(user_id, provider)`. |
| `user_training_settings` | `user_id (uuid PK/FK)`, `zone_model (default 'hr_zones')`, `threshold_pace_sec (int)`, `lthr (int)`, `hr_max (int)`, `vdot (numeric)`, `target_race_distance_m`, `target_race_time_sec`, `weekly_target_distance_m (int nullable)`, `theme ('dark'/'light')`, `home_tile_prefs (jsonb)` | `zone_model` memakai `'hr_zones' \| 'threshold_pace' \| 'daniels_vdot' \| 'event_based'` dengan default `'hr_zones'` (Friel `% LTHR`). Perubahan nilai zona memicu recalculation job. `weekly_target_distance_m` menyimpan target jarak mingguan Mode `Free` (opsional, fallback otomatis §4.5 bila `NULL`). |
| `activities` | `id (uuid PK)`, `user_id (FK)`, `external_source`, `external_id`, `sport_type (text default 'Run')`, `title (text nullable)`, `started_at (timestamptz)`, `distance_m`, `elapsed_sec`, `moving_sec`, `avg_pace_sec`, `gap_sec`, `ngp_sec`, `avg_hr`, `max_hr`, `elev_gain_m`, `avg_cadence`, `rtss (numeric)`, `hrtss (numeric)`, `hr_drift_pct (numeric)`, `efficiency_factor (numeric)`, `zone_seconds (jsonb)`, `impact_analysis (jsonb)`, `stream_r2_key`, `stream_preview (jsonb)`, `is_estimated (bool)`, `match_status ('unlinked'/'linked'/'extra')`, `planned_session_id (FK nullable)` | Index unik `(user_id, external_source, external_id)`; index `(user_id, started_at DESC)`. `sport_type` bernilai `'Run' \| 'TrailRun' \| 'VirtualRun' \| 'Strength'`. `title` bersifat opsional (diisi nama dari provider/impor/edit user atau fallback rule-based §4.4). `stream_preview` menyimpan 450 titik hasil LTTB untuk respon super cepat. |
| `activity_laps` | `id (uuid PK)`, `activity_id (FK)`, `lap_index`, `distance_m`, `duration_sec`, `avg_pace_sec`, `avg_hr`, `elev_gain_m`, `avg_cadence` | Index `(activity_id, lap_index)`. |
| `personal_bests` | `id (uuid PK)`, `user_id (FK)`, `distance_bucket ('1k'/'5k'/'10k'/'hm'/'fm')`, `activity_id (FK)`, `elapsed_sec`, `achieved_at` | Unique `(user_id, distance_bucket)`. |
| `daily_wellness` | `id (uuid PK)`, `user_id (FK)`, `date (date)`, `sleep_score`, `sleep_sec`, `rhr`, `vo2max`, `hrv_rmssd`, `daily_load`, `ctl`, `atl`, `tsb`, `readiness_score`, `readiness_status`, `recovery_hours_eod` | Unique `(user_id, date)`. |
| `training_blocks` | `id (uuid PK)`, `user_id (FK)`, `event_name`, `event_distance_m`, `event_date (date)`, `target_time_sec`, `methodology`, `status ('active'/'recovery'/'completed'/'cancelled')`, `recovery_end_date`, `created_at` | Hanya boleh 1 block `active` / `recovery` per user (`partial unique index`). |
| `planned_sessions` | `id (uuid PK)`, `block_id (FK)`, `user_id (FK)`, `scheduled_date (date)`, `phase ('base'/'build'/'peak'/'taper'/'recovery')`, `session_type ('easy'/'threshold'/'interval'/'long'/'strength'/'rest'/'race')`, `title`, `target_distance_m`, `target_duration_sec`, `target_pace_min_sec`, `target_pace_max_sec`, `target_hr_min`, `target_hr_max`, `target_load`, `segments (jsonb)`, `notes`, `status ('scheduled'/'completed'/'shifted'/'skipped'/'needs_confirmation')`, `linked_activity_id (FK nullable)` | Index `(user_id, scheduled_date)`. Untuk `session_type = 'strength'`, `segments (jsonb)` menyimpan daftar gerakan dumbbell-only beserta `category`, `equipment`, `sets`, `reps`, `restSec`, dan `description` untuk halaman `Detail Sesi`. |
| `plan_revisions` | `id (uuid PK)`, `block_id (FK)`, `reason`, `snapshot_sessions (jsonb)`, `is_undone (bool)`, `created_at` | Menyimpan state sebelum auto-shift untuk fungsi Undo 1 klik. |
| `pause_periods` | `id (uuid PK)`, `user_id (FK)`, `block_id (FK nullable)`, `reason ('injury'/'sick'/'busy')`, `started_at`, `planned_end_date`, `ended_at (nullable)` | Menandai mode aktif `Jeda`. |
| `gears` | `id (uuid PK)`, `user_id (FK)`, `type ('shoe'/'apparel')`, `name`, `brand`, `total_distance_m`, `max_distance_m`, `session_tags (text[])`, `is_default`, `is_retired` | `session_tags` bernilai `['easy','speed','long']` untuk saran pakaian. |
| `activity_gears` | `activity_id (FK)`, `gear_id (FK)` | Composite PK `(activity_id, gear_id)`. |
| `sync_jobs` | `id (uuid PK)`, `user_id (FK)`, `type ('initial_import'/'file_import'/'recalculate')`, `status ('queued'/'running'/'done'/'failed')`, `total_items`, `processed_items`, `error_message`, `updated_at` | Dipakai untuk progress bar non-blocking di UI saat onboarding & ganti zona. |

> **Keputusan Desain Skema v1.1 (Additive / Non-Breaking):**
> - Default `user_training_settings.zone_model` diubah dari `'threshold_pace'` menjadi `'hr_zones'` (Friel 7-zona `% LTHR`: `z1..z4, z5a, z5b, z5c`), dengan aturan fallback ke 5 zona pace (`usedPaceFallback = true` → `isEstimated = true`) apabila coverage HR `< 50%`.
> - Kolom JSONB `activities.zone_seconds` diperkaya secara **additive** (nol migrasi DDL kolom DB) dengan sub-key opsional `z5a`, `z5b`, `z5c` saat menggunakan Friel `% LTHR`, sambil tetap mempertahankan invariant `z5 = z5a + z5b + z5c`.
> - Kolom `activities.title` (`text nullable`) dan `user_training_settings.weekly_target_distance_m` (`integer nullable`) bersifat **additive** sehingga migrasi DB (`ALTER TABLE ... ADD COLUMN ...`) tidak merusak baris maupun endpoint v1.0 yang sudah ada.
> - Kolom `run_type` **tidak** disimpan di tabel `activities`; nilai `runTypeLabel` selalu dihitung dinamis secara rule-based (§4.4) di layer service saat menyajikan respons API agar tetap konsisten apabila pengguna mengubah `Zone Model` / `LTHR` / `Threshold Pace` dan menghindari inkonsistensi data.

### 6.3 Format File Stream di Cloudflare R2
- **Key:** `streams/{userId}/{activityId}.json.gz`
- **Struktur Kolom:**
  ```json
  {
    "v": 1,
    "sampleRateHz": 1,
    "time": [0, 1, 2, 3],
    "lat": [-6.2088, -6.2089],
    "lng": [106.8456, 106.8457],
    "alt": [12.4, 12.5],
    "paceSec": [358, 355],
    "hr": [142, 143],
    "cadence": [174, 174]
  }
  ```
- Format *columnar array* sebelum `gzip` membuat ukuran file sangat ringkas (~30–60 KB per 1 jam lari) dan cepat dibaca kembali oleh Web Vue Fase 2.

---

## 7. Kontrak REST API (`/api/v1`)

Seluruh endpoint menghasilkan dokumentasi OpenAPI 3.1 di `/api/docs` untuk codegen klien Dart & TypeScript.

| Domain | Method & Path | Fungsi Utama |
|---|---|---|
| **Auth** | `POST /auth/register`, `POST /auth/login`, `POST /auth/google`, `POST /auth/refresh`, `POST /auth/logout` | Autentikasi Email/Password & Google Sign-In, rotasi Refresh Token. |
| **Integrations & Sync** | `POST /integrations/intervals/connect`, `DELETE /integrations/intervals`, `GET /integrations/status`, `POST /sync/trigger`, `GET /sync/jobs/:id`, `POST /imports/activities` | Koneksi & verifikasi Intervals.icu, pemicu delta sync, polling progres impor awal, upload `.fit`/`.tcx`/`.gpx`/`.zip`. |
| **Webhooks** | `POST /webhooks/intervals` | Penerima webhook real-time dari Intervals.icu (validasi secret header). |
| **Beranda (Aggregated)** | `GET /home/summary` | **1-shot payload** untuk mobile: `app_mode`, 4 tile status (`recovery_hours`, `readiness`, `training_load`, `sleep_score`), tile lebar mode aktif (termasuk `dailySuggestion` + `weeklyTargetDistanceM` pada Free, serta progres minggu/event + `estimatedFinishSec` + `pendingMissedSession` pada Training), `latestActivitySplits[]`, dan 10 aktivitas terbaru (`title`, `runTypeLabel`) + status sync. |
| **Activities** | `GET /activities`, `GET /activities/:id`, `GET /activities/:id/streams?resolution=mobile\|full`, `PATCH /activities/:id` (catatan, judul & gear) | Daftar terpaginasi (`title`, `runTypeLabel`), detail metrik + `impact_analysis` + `nextPlannedSession` + `zoneBoundaries` + laps, stream LTTB (~450 titik) untuk mobile atau gzip penuh untuk Web Fase 2. |
| **Plan & Blocks** | `GET /plan/current`, `DELETE /plan/current`, `POST /plan/blocks/preview`, `POST /plan/blocks`, `GET /plan/sessions/:id`, `PATCH /plan/sessions/:id`, `POST /plan/sessions/:id/resolve-missed`, `POST /plan/revisions/:id/undo`, `POST /plan/pause`, `POST /plan/pause/end`, `GET /plan/races` | Wizard Block preview & create, batalkan/hapus plan aktif (soft-cancel → `Free`), kalender & detail sesi, respon *"skip atau belum tercatat?"*, auto-shift & Undo, Mode Jeda, riwayat race (`status != 'cancelled'`). |
| **Performance** | `GET /performance/overview?range=4w\|3m\|6m\|1y`, `GET /performance/pbs` | Data seri `CTL/ATL/TSB`, volume mingguan, distribusi intensitas zona, grafik `EF` (*Pace pada HR sama*), dan rekor PB. |
| **Profile, Zones & Gear** | `GET /profile/settings`, `PATCH /profile/settings`, `GET /gears`, `POST /gears`, `PATCH /gears/:id`, `DELETE /gears/:id`, `GET /account/export`, `DELETE /account` | Pengaturan Zone Model, threshold & `weeklyTargetDistanceM` (memicu recalculation job), CRUD sepatu & pakaian, ekspor data penuh & hapus akun. |

### 7.1 Kontrak Field Additive v1.1 (Selaras Hi-Fi Wave 1 — Non-Breaking)
Seluruh field v1.0 tetap dipertahankan tanpa mengubah struktur atau tipe yang sudah ada. Penambahan berikut bersifat **additive** dan aman untuk klien yang sudah berjalan:

1. **`GET /api/v1/home/summary`:**
   - `recentActivities[]`: menambahkan `title: string` (aturan fallback §4.4) dan `runTypeLabel: string` (`"Easy" | "Recovery" | "Tempo" | "Threshold" | "Interval" | "Long Run" | "Race"`).
   - **Top-level:** menambahkan `latestActivitySplits: Array<{ lapIndex: number; distanceM: number; avgPaceSec: number | null; avgHr: number | null }>` (berisi split aktivitas terbaru untuk merender *mini bar chart* split di Kartu Lari Terbaru; `[]` bila aktivitas belum memiliki lap).
   - `modeTile` saat `mode === 'free'`: menambahkan:
     - `dailySuggestion`: `{ type: 'rest' | 'recovery' | 'easy' | 'threshold' | 'long', title: string, targetZone: string | null, distanceRangeKm: [number, number] | null, paceMinSec: number | null, paceMaxSec: number | null, reason: string }` (sesuai §4.5).
     - `weeklyTargetDistanceM: number` dan `weeklyTargetSource: 'user' | 'auto'`.
   - `modeTile` saat `mode === 'training' | 'recovery'`:
     - Pada objek `block`: menambahkan `currentWeek: number`, `totalWeeks: number`, `progressPct: number`, `estimatedFinishSec: number | null` (sesuai §5.4), dan `weeklyTargetDistanceM: number | null` (akumulasi target jarak sesi pada minggu berjalan).
     - Pada `modeTile`: menambahkan `pendingMissedSession: { id: string, scheduledDate: string, title: string, sessionType: string, targetDistanceM: number | null } | null` (sesi berstatus `needs_confirmation` terbaru agar Beranda Mode Training dapat merender prompt hari kosong secara langsung).
   - **Top-level `tileDetails` (Aditif untuk Bottom Sheet Penjelasan 4 Status Tiles):** Mempertahankan struktur `tiles` lama (`recoveryHours`, `readiness`, `trainingLoad`, `sleepScore`) 100% tanpa perubahan, dan menambahkan objek `tileDetails` yang seluruh bahannya diambil dari data yang sudah dihitung di `WellnessService.getHomeSummary` tanpa query DB tambahan:
     ```json
     {
       "tileDetails": {
         "recovery": {
           "baseHours": 22.4,
           "hoursElapsed": 4.2,
           "latestActivityId": "uuid-or-null",
           "latestActivityTitle": "Threshold 10.2 km",
           "latestLoad": 78,
           "z4PlusZ5Min": 24.5,
           "hrDriftPct": 6.2,
           "sleepModifierPct": -10,
           "insight": "Tubuh masih dalam fase pemulihan (±18 jam). Prioritaskan lari pemulihan Z1–Z2 atau istirahat aktif."
         },
         "readiness": {
           "score": 72,
           "status": "cukup",
           "tsb": -4.5,
           "tsbScore": 42.8,
           "sleepScore": 82,
           "rhrToday": 52,
           "rhrBaseline14d": 51,
           "rhrDelta": 1,
           "rhrScore": 79,
           "weightsUsed": { "tsb": 40, "sleep": 30, "rhr": 30 },
           "redistributed": false,
           "insight": "Kesiapan cukup. Pertahankan intensitas aerobik (Z2–Z3) dan hindari lonjakan beban berlebih hari ini."
         },
         "trainingLoad": {
           "todayLoad": 48,
           "atl": 52.4,
           "ctl": 47.9,
           "tsb": -4.5,
           "loadRatio": 0.92,
           "formStatus": "optimal",
           "insight": "Beban hari ini (48) seimbang dengan rata-rata 7 hari (ATL 52), menjaga ritme latihan tetap stabil."
         },
         "sleep": {
           "score": 82,
           "sleepSec": 26700,
           "date": "2026-12-13",
           "source": "intervals_icu",
           "recoveryEffectLabel": "Mempercepat pulih (-10%)",
           "insight": "Kualitas tidur sangat baik (82). Membantu mempercepat pemulihan (-10% sisa jam pulih) dan menjaga kesiapan."
         }
       }
     }
     ```
   - **Aturan Deterministik (Rule-Based) `tileDetails.*.insight` (Pure Function, Tanpa LLM):**
     - `recovery.insight`:
       - `latestActivityId === null`: `"Belum ada aktivitas lari tercatat. Mulai lari ringan untuk melihat estimasi waktu pulih."`
       - `recoveryHours <= 0.5`: `"Pemulihan penuh tercapai. Kamu siap menjalani sesi latihan berkualitas atau intensitas sesuai jadwal."`
       - `recoveryHours < 12`: `"Sisa pemulihan ringan (±<round> jam). Lari santai Z1–Z2 sudah aman dilakukan hari ini."`
       - `recoveryHours < 24`: `"Tubuh masih dalam fase pemulihan (±<round> jam). Prioritaskan lari pemulihan Z1–Z2 atau istirahat aktif."`
       - `recoveryHours >= 24`: `"Beban lari terakhir masih terasa (±<round> jam). Disarankan istirahat atau lari sangat ringan Z1–Z2."`
     - `readiness.insight`:
       - `score === null`: `"Data kesiapan belum tersedia. Hubungkan atau sinkronkan data latihan dan wellness terbaru."`
       - `status === 'optimal'` (`≥ 75`): `"Kesiapan optimal. Tubuh berada dalam kondisi baik untuk sesi berkualitas seperti Threshold atau Long Run."`
       - `status === 'cukup'` (`50–74`): `"Kesiapan cukup. Pertahankan intensitas aerobik (Z2–Z3) dan hindari lonjakan beban berlebih hari ini."`
       - `status === 'perlu_pulih'` (`< 50`): `"Kesiapan menurun. Prioritaskan istirahat, tidur cukup, atau lari pemulihan sangat ringan."`
       - Catatan: Bila `redistributed === true`, UI menampilkan keterangan tambahan bahwa bobot dialihkan karena data tidur/RHR belum tersedia.
     - `trainingLoad.insight`:
       - `atl === 0 && todayLoad === 0`: `"Belum ada beban latihan tercatat dalam 7 hari terakhir. Mulailah dengan volume ringan yang konsisten."`
       - `todayLoad === 0`: `"Belum ada beban latihan hari ini. Rata-rata beban 7 hari (ATL) saat ini <round(atl)> dengan form <formLabel>."`
       - `loadRatio > 1.3`: `"Beban hari ini (<round(todayLoad)>) jauh di atas rata-rata 7 hari (ATL <round(atl)>). Pastikan pemulihan cukup sebelum sesi berat berikutnya."`
       - `loadRatio >= 0.8`: `"Beban hari ini (<round(todayLoad)>) seimbang dengan rata-rata 7 hari (ATL <round(atl)>), menjaga ritme latihan tetap stabil."`
       - `loadRatio < 0.8`: `"Beban hari ini (<round(todayLoad)>) lebih ringan dari rata-rata 7 hari (ATL <round(atl)>), membantu menurunkan kelelahan."`
     - `sleep.insight`:
       - `score === null`: `"Data tidur terbaru belum masuk dari Huawei Health ke Intervals.icu. Pastikan sinkronisasi pagi sudah berjalan."`
       - `score >= 80`: `"Kualitas tidur sangat baik (<score>). Membantu mempercepat pemulihan (-10% sisa jam pulih) dan menjaga kesiapan."`
       - `score >= 60`: `"Kualitas tidur cukup (<score>). Tidak menambah beban pemulihan, namun jaga konsistensi durasi tidur malam ini."`
       - `score < 60`: `"Kualitas tidur kurang optimal (<score>). Menambah estimasi waktu pulih (+15%) — pertimbangkan intensitas lebih ringan hari ini."`
     - `readiness.weightsUsed` bernilai persentase ter-normalisasi (`0–100`, total `100`) sesuai komponen yang tersedia (`tsb`, `sleep`, `rhr`). `sleep.recoveryEffectLabel` bernilai `"Mempercepat pulih (-10%)"` (`≥ 80`), `"Netral (0%)"` (`60–79`), `"Memperlambat pulih (+15%)"` (`< 60`), atau `"Belum tersedia"` (`null`).
2. **`GET /api/v1/activities`:**
   - Setiap item pada `items[]` menambahkan `title: string` dan `runTypeLabel: string`.
3. **`GET /api/v1/activities/:id`:**
   - Top-level menambahkan `title: string`, `runTypeLabel: string`, `nextPlannedSession: { id: string, scheduledDate: string, title: string, sessionType: string, targetDistanceM: number | null, targetDurationSec: number | null } | null` (sesi terjadwal terdekat berikutnya pada Mode `Training` untuk baris `"Besok: ..."` di Kartu Dampak; `null` pada Mode `Free`/`Jeda`), dan **`zoneBoundaries`** *(aditif/nullable, tanpa query DB tambahan karena diekspos dari `resolveZoneBoundaries(config)` yang sudah dihitung di `getActivityDetail`)*:
     ```json
     {
       "zoneBoundaries": {
         "model": "hr_zones",
         "hrMethod": "friel_lthr",
         "lthr": 170,
         "thresholdPaceSec": 300,
         "hrZones": [
           { "zone": "z1", "label": "Pemulihan", "minHr": 0, "maxHr": 144 },
           { "zone": "z2", "label": "Aerobik", "minHr": 145, "maxHr": 152 },
           { "zone": "z3", "label": "Tempo", "minHr": 153, "maxHr": 161 },
           { "zone": "z4", "label": "Sub-Threshold", "minHr": 162, "maxHr": 169 },
           { "zone": "z5a", "label": "Super-Threshold", "minHr": 170, "maxHr": 174 },
           { "zone": "z5b", "label": "VO2 Max", "minHr": 175, "maxHr": 181 },
           { "zone": "z5c", "label": "Anaerobik", "minHr": 182, "maxHr": null }
         ],
         "paceZones": [
           { "zone": "z1", "label": "Pemulihan", "minPaceSecPerKm": 388, "maxPaceSecPerKm": null },
           { "zone": "z2", "label": "Aerobik", "minPaceSecPerKm": 340, "maxPaceSecPerKm": 388 },
           { "zone": "z3", "label": "Tempo", "minPaceSecPerKm": 315, "maxPaceSecPerKm": 340 },
           { "zone": "z4", "label": "Threshold", "minPaceSecPerKm": 295, "maxPaceSecPerKm": 315 },
           { "zone": "z5", "label": "VO2 Max", "minPaceSecPerKm": null, "maxPaceSecPerKm": 295 }
         ]
       }
     }
     ```
   - **Kompatibilitas & Aturan Klien `zoneBoundaries`:** Tidak mengubah struktur wajib `zoneSeconds` (`z1..z5`, dengan tambahan opsional `z5a`, `z5b`, `z5c` pada `friel_lthr` di mana `z5 = z5a + z5b + z5c`); mobile membaca `zoneBoundaries` dan `z5a`/`z5b`/`z5c` secara defensif (nullable). Jika `isEstimated === false && zoneBoundaries.model === 'hr_zones'`, tampilkan rentang `hrZones` (`bpm`, 7 zona Friel bila tersedia `z5a`–`z5c`); jika `isEstimated === true` atau model berbasis pace, tampilkan rentang `paceZones` (`/km`, 5 zona). `zoneBoundaries` merepresentasikan konfigurasi ambang pelari saat ini (konsisten dengan cara `intensityFactor` dihitung di `getActivityDetail`).
4. **`DELETE /api/v1/plan/current` & `GET /api/v1/plan/races`:**
   - `DELETE /api/v1/plan/current`: membatalkan block `active`/`recovery` via soft-cancel (§5.5) dan menutup jeda aktif. Respon `200 OK`: `{ "mode": "free", "cancelledBlockId": "<uuid>", "closedPauseCount": 0 }`; mengembalikan `404 Not Found` apabila user tidak memiliki block `active` / `recovery`.
   - `GET /api/v1/plan/races`: hanya mengembalikan block dengan `status != 'cancelled'` (block yang dibatalkan disembunyikan dari Riwayat Race).
5. **`GET /api/v1/plan/sessions/:id` & `POST /api/v1/plan/blocks[/preview]` (Detail Sesi Strength & Penjelasan Workout):**
   - `POST /api/v1/plan/blocks/preview` dan `POST /api/v1/plan/blocks` menerima field opsional `includeStrength?: boolean` (default `true`).
   - Pada `GET /api/v1/plan/sessions/:id` (dan `sessions[]` dari `GET /api/v1/plan/current`), setiap item `session.segments[]` untuk sesi `strength` menyertakan field additive di samping `label`/`durationSec`/`zone`:
     ```json
     {
       "label": "DB Goblet Squat",
       "category": "lower",
       "equipment": "dumbbell",
       "sets": 3,
       "reps": "10",
       "restSec": 60,
       "zone": "Z2",
       "description": "Pegang 1 dumbbell di depan dada. Turun perlahan hingga paha sejajar lantai, jaga punggung netral untuk kekuatan quadriceps & stabilitas lutut."
     }
     ```
   - **Aturan Rendering Klien Flutter (`SessionDetailScreen` & `PlanSessionSegment.fromJson`):** Membaca field additive secara defensif (*nullable*):
     - Untuk sesi lari (`sets`/`reps`/`description` bernilai `null`), kartu `STRUKTUR SEGMEN` tetap merender baris ringkas `label` + `jarak · durasi · pace · zona`.
     - Untuk sesi `strength` (atau segmen yang memiliki `sets`/`reps`/`description`), kartu merender header gerakan (`label` + badge kategori/alat `Dumbbell` atau `Bodyweight`), metadata `sets × reps` + `istirahat X dtk` / `durasi`, dan sub-teks `description` penjelasan teknik & fokus otot di bawahnya.

---

## 8. Arsitektur Mobile Flutter (Fase 1) & Web Vue 3 (Fase 2)

### 8.1 Mobile Flutter (Fase 1 Android)
- **Struktur Layer (`Clean Feature-First`):** `data` (API client Dio + Drift DAOs + `flutter_secure_storage`) → `domain` (model entitas & repository interfaces) → `presentation` (Riverpod `AsyncNotifier` + screen/widgets).
- **Offline-First & Delta Sync Strategy:**
  - Setiap halaman membaca dari **Drift SQLite** terlebih dahulu (tampilan instan `< 300 ms`), sementara `SyncController` memanggil `GET /home/summary` dan delta `activities?updated_after=...` secara senyap saat `AppLifecycleState.resumed` atau saat pengguna menarik layar (*pull-to-refresh*).
  - Aksi penulisan (menandai skip/shift, tambah gear, edit catatan) disimpan optimistik atau antre di tabel lokal jika offline.
  - Khusus aksi **Hapus / Batalkan Plan** (`DELETE /api/v1/plan/current`): setelah respon `200 OK`, aplikasi langsung me-refresh `GET /home/summary` dan `GET /plan/current`, membersihkan cache `pendingMissedSession` lokal, lalu merender state Mode `Free` di Tab `Beranda` dan Tab `Plan`.
- **Design Tokens dari [style_tile.html](file:///Users/gallangsadewa/Documents/anti%20gravity%20project/running%20track/style_tile.html):**
  - **Tipografi:** `Plus Jakarta Sans` (weight 400–800) dengan `FontFeature.tabularFigures()` wajib pada seluruh angka metrik.
  - **Token Warna Utama:**

| Peran | Dark Mode *(Utama)* | Light Mode |
|---|---|---|
| Background (`--bg`) | `#121417` | `#F6F7F9` |
| Surface / Card (`--surface` / `--surface2`) | `#1B1F24` / `#242A31` | `#FFFFFF` / `#EEF1F4` |
| Border (`--line`) | `#2C333B` | `#E1E5EA` |
| Text / Muted | `#EEF1F4` / `#8B95A1` | `#14181D` / `#667180` |
| Aksen Hijau (`--accent`) | `#4ADE80` (ink `#06210F`) | `#16A34A` (ink `#FFFFFF`) |
| Pace / HR / Fatigue | `#5AA9FF` / `#FF6B6B` / `#A78BFA` | `#2563EB` / `#E5484D` / `#7C3AED` |
| Zona `Z1` → `Z5` | `#7DD3FC`, `#5EEAD4`, `#FDE047`, `#FB923C`, `#F87171` | `#0EA5E9`, `#14B8A6`, `#CA8A04`, `#EA580C`, `#DC2626` |

- **Status Tiles Beranda (`StatusTilesGrid` — Visual Gradasi Berwarna Solid & Bottom Sheet Penjelasan):**
  - **Gradasi Berwarna Solid (*Solid-Tinted Gradient*) & Border Tint:** Setiap tile menggunakan `LinearGradient` (`Alignment.topLeft` → `Alignment.bottomRight`) yang memadukan warna aksen tile secara lebih solid di atas `--surface` (`t.surface`) menggunakan `Color.alphaBlend`, ditambah border `1 px` dengan tint aksen yang jelas di atas `--line` (`t.line`) agar tiap metrik langsung *standout* namun tetap nyaman dibaca (bukan neon):
    - **Dark Mode:** gradasi dari `Color.alphaBlend(accent.withValues(alpha: 0.28), t.surface)` ke `Color.alphaBlend(accent.withValues(alpha: 0.12), t.surface)` di atas `#1B1F24`; border `Color.alphaBlend(accent.withValues(alpha: 0.45), t.line)`.
    - **Light Mode:** gradasi dari `Color.alphaBlend(accent.withValues(alpha: 0.20), t.surface)` ke `Color.alphaBlend(accent.withValues(alpha: 0.08), t.surface)` di atas `#FFFFFF`; border `Color.alphaBlend(accent.withValues(alpha: 0.38), t.line)`.
    - **Peta Warna Aksen per Tile (`AppColorTokens`):**
      - `Recovery time`: `null` → `t.muted`; `≤ 0.5 jam` → `t.accent`; `< 24 jam` → `t.pace`; `≥ 24 jam` → `t.z4`.
      - `Readiness`: `t.readinessColor(status)` (`optimal` → `t.accent`, `cukup` → `t.warning`, `perlu_pulih` → `t.hr`, `null` → `t.muted`).
      - `Training load`: `t.fatigue` (`#A78BFA` / `#7C3AED`).
      - `Sleep score`: `sleepScore != null` → `t.z1` (`#7DD3FC` / `#0EA5E9`), `null` → `t.muted`.
  - **Affordance Tap & Offline Cache:** Setiap tile dibungkus `InkWell` (`BorderRadius.circular(20)`) dengan ikon `Icons.info_outline` / chevron halus (`14 px`, `t.muted`) di pojok kanan atas sejajar label. Data `tileDetails` dari `GET /home/summary` ikut tersimpan di cache **Drift SQLite** (`HomeSummary` JSON cache) sehingga ke-4 Bottom Sheet Penjelasan tetap bisa dibuka saat offline.

- **Implementasi Urutan Layar & Grafik Interaktif Tersinkron (`Detail Activity` — Hi-Fi Wave 1):**
  - Urutan komponen halaman mengikuti desain Hi-Fi Wave 1: `Ringkasan 3 Kolom` (`Jarak`, `Pace`, `Dampak`) → `Strip 4 Metrik Sekunder` (`Waktu`, `HR rata/maks`, `Elevasi`, `Cadence`) → `Peta Rute` (`maplibre_gl`) → `Kartu Dampak` (+ `nextPlannedSession` `"Besok: ..."`, chip `"Kenapa?"`, & chip `"Atur zona"`) → **3 Panel Grafik Terpisah** → `Bar Distribusi Zona (1 Baris)` (tetap menampilkan 5 label ringkas `Z1–Z5` dengan `Z5 = Z5a+Z5b+Z5c`; ketuk untuk membuka **Bottom Sheet Detail Zona** berisi **7 baris Friel `Z1–Z4, Z5a–Z5c`** dalam `bpm` bila `hr_zones` aktif & `isEstimated == false` dengan warna `--z5` bertingkat untuk `Z5a`/`Z5b`/`Z5c`, atau **5 baris `Z1–Z5`** dalam `/km` bila pace/fallback `Perkiraan`, lengkap dengan durasi `mm:ss`, persentase, nama/manfaat, penanda sumber zona, & shortcut `Atur zona`) → `Tabel 5 Lap Pertama (+ baris lipat "… N lap")` → `Akordeon Detail teknis & Penjelasan`.
  - Bagian grafik dipecah menjadi **3 panel `CustomPainter` terpisah secara vertikal**: 1) **Panel Pace** (garis `--pace` + rata-rata & garis target pace sesi), 2) **Panel Detak Jantung** (garis `--hr` + rata/maks & penanda `drift +X%`), dan 3) **Panel Elevasi** (area abu-abu + kenaikan total `naik +Xm`). Panel Pace dan Detak Jantung turut menggambar siluet/area profil elevasi tipis di latar belakang sebagai pembanding topografi, dengan masing-masing panel dibungkus `RepaintBoundary` agar hanya layer garis scrubber yang digambar ulang saat disentuh (60–120fps).
  - Seluruh 3 panel berbagi **satu `ValueNotifier<int?> activeIndex`**: `GestureDetector` pada salah satu panel menghitung indeks titik $i \in [0..N]$ dari posisi horizontal jari lalu memperbarui `activeIndex`, yang langsung menggerakkan: 1) garis scrubber vertikal & tooltip nilai pada **ketiga panel secara bersamaan**, dan 2) koordinat marker `(lat[i], lng[i])` pada **MapLibre GL** (`maplibre_gl`) tanpa me-rebuild halaman.
  - Memicu `HapticFeedback.selectionClick()` ketika jari melewati batas kilometer/lap atau titik anotasi drift (menghormati *Reduce Motion* OS untuk transisi UI).

### 8.2 Web Companion (Fase 2 — Vue 3)
- Stack: **Vue 3 + TypeScript + Vite + Pinia + Tailwind CSS** mengonsumsi schema OpenAPI backend yang sama.
- Menggunakan **Apache ECharts** dengan parameter `?resolution=full` untuk inspeksi stream per 1 detik, *dataZoom / brush* pemilihan interval manual, serta **MapLibre GL JS** untuk peta rute dark-mode.
- Hosting statis gratis di **Cloudflare Pages** dengan biaya \$0.

---

## 9. Keamanan, Privasi & Kepatuhan Data Kesehatan

- **Enkripsi Kredensial Eksternal:** API Key & OAuth refresh token Intervals.icu milik pengguna dienkripsi di aplikasi backend menggunakan **AES-256-GCM** dengan master key pada environment variable terpisah sebelum ditulis ke PostgreSQL.
- **Autentikasi Klien:** Access Token JWT berumur pendek (`15 menit`) + Rotating Refresh Token (`30 hari`) disimpan pada Android Keystore via `flutter_secure_storage` di Flutter dan `HttpOnly; Secure; SameSite=Lax` cookie pada Web Fase 2.
- **Validasi Webhook & Rate Limit:** Endpoint `/webhooks/intervals` memvalidasi token rahasia/signature pada header; endpoint publik dilindungi `@fastify/rate-limit`.
- **Hak Pengguna atas Data Kesehatan:** Tersedia endpoint & tombol UI untuk **Ekspor Semua Data (JSON + arsip aktivitas)** dan **Hapus Akun Permanen** (menghapus baris DB + file stream di R2 secara tuntas, serta memutus koneksi eksternal).

---

## 10. Infrastruktur, Hosting Bertahap & Strategi Testing

### 10.1 Blueprint Hosting Tier 1 (\$0 / bulan untuk Dev & MVP Awal)

| Komponen | Layanan Tier 1 | Catatan Teknis Kritis (*Scale-to-Zero Friendly*) |
|---|---|---|
| **NestJS API** | **Vercel Functions** (Hobby Free, Fluid Compute, region `sin1`, tanpa kartu) atau **Fly.io** / **Render Free** | Memisahkan `createApp()` (`bootstrap.ts`) untuk entrypoint `api/index.ts` di Vercel (300s default, `waitUntil` untuk background job) serta tetap kompatibel dengan `Dockerfile` (`--max-old-space-size=384`) untuk migrasi ke VPS. |
| **PostgreSQL** | **Neon Free** (1 GB, 100 CU-jam/bln, auto-suspend 5 mnt idle) | **Penting:** Jangan jalankan `pg-boss` polling tiap detik agar kuota CU tidak habis saat idle. Pemrosesan berat hanya dipicu saat ada request API, webhook masuk, atau cron harian. |
| **Stream Storage** | **Supabase Storage Free** (1 GB, S3-compatible `ap-southeast-1` + `forcePathStyle: true` — tanpa kartu) atau **Cloudflare R2 Free** (10 GB, 0 egress fee) | Cukup untuk puluhan ribu aktivitas GPS+HR terkompresi melalui adapter S3 `R2StreamStorage`. |
| **Cron Harian** | **GitHub Actions Cron** / **Cloudflare Worker Cron** (1×/hari pukul `04:00 WIB`) | Melakukan *wake-up* `GET /api/v1/health` lalu menembak `POST /api/v1/internal/cron/daily` ber-API-key untuk mengecek hari kosong & meluruhkan status block. |

### 10.2 Jalur Migrasi ke Tier 2 (Saat Dipakai Komunitas Rutin)
- Ketika komunitas mulai aktif dan membutuhkan pekerja latar 24/7 tanpa *cold start*, pindahkan `Dockerfile` yang sama ke **1 VPS Docker** (2 GB RAM, ~Rp70.000–Rp100.000/bulan) dengan **Docker Compose + Caddy (auto-HTTPS) + PostgreSQL lokal** dan aktifkan worker `pg-boss` penuh untuk antrean impor & recalculation, sambil tetap mempertahankan Cloudflare R2.

### 10.3 Strategi Testing & CI/CD
- **Pure Engine Unit Tests (Vitest / Jest — target coverage ~100%):** Menguji seluruh rumus `metrics-engine` (GAP Minetti, rTSS, TRIMP, CTL/ATL/TSB, interpolasi HR 5-detik, LTTB, deteksi PB), `impact-engine` (seluruh matriks level & verdict + fallback tanpa HR), dan `plan-engine` (guardrail +10%, deload, aturan 2 lari/hari, Auto-Shift & Undo).
- **Integration Tests:** Menguji pipeline ingestion menggunakan fixture file `.fit`/`.tcx`/`.gpx` nyata dan mock response API Intervals.icu.
- **Flutter Tests:** Golden/widget test untuk komponen kartu dampak & grafik `CustomPainter`, serta unit test migrasi/query Drift SQLite.

---

## 11. Rencana Milestone Implementasi Fase 1 (MVP Android)

| Milestone | Fokus Pekerjaan | Deliverable Utama |
|---|---|---|
| **M0: Penyelarasan & Setup** | Revisi wireframe Figma (Backlog #1–#6 sesuai PRD §4), inisialisasi monorepo (`backend/`, `mobile/`), setup Neon DB + Cloudflare R2 + CI GitHub Actions. | Wireframe v2 siap implementasi, repo & skema migrasi DB awal berjalan. |
| **M1: Auth & Ingestion Pipeline** | Modul Auth (Email + Google Sign-In), enkripsi AES-256-GCM, `IntervalsProvider` (API Key + Webhook + batch initial import + filter Strava), `FileImportProvider` (`.fit`/`.tcx`/`.gpx`/`.zip`), R2 stream storage. | Backend dapat menarik riwayat 1 tahun + file lama, menyaring duplikat, dan menyimpan stream gzip. |
| **M2: Metrics & Impact Engine** | Implementasi penuh `metrics-engine` (4 Zone Model, GAP, rTSS/hrTSS, CTL/ATL/TSB, HR Drift, EF, Recovery Time, Readiness, PB) + `impact-engine` (`impact_analysis` + `"Kenapa?"`) + suite unit test lengkap. | Seluruh kalkulasi fisiologis lulus 100% unit test & API `GET /home/summary` + `/activities/:id` siap. |
| **M3: Plan, Block & Auto-Shift** | Wizard Block generator (6 metodologi + Norwegian guard), Auto-Match (termasuk 2 lari/hari), prompt hari kosong, Auto-Shift + Undo (`plan_revisions`), Mode Jeda, cron harian, Gear. | State machine 4 mode & seluruh endpoint `/plan/*` dan `/gears/*` berfungsi penuh. |
| **M4: Flutter Core, Beranda & Detail Activity** | Theme `style_tile.html` (Dark/Light), Riverpod + Drift offline cache, Onboarding flow, Tab `Beranda`, `Detail Activity` lengkap (`CustomPainter` scrubber + `MapLibre GL` + haptic + sheet `"Kenapa?"` + inline expand). | Aplikasi Android dapat dipakai langsung oleh developer pasca-lari dengan Samsung S25 FE + Watch Fit 4. |
| **M5: Flutter Plan, Performa & Profil** | Tab `Plan` (Kalender, Wizard Block, Detail Sesi, Mode Jeda, Undo), Tab `Performa` (Kurva CTL/ATL/TSB, Volume, Zona, Pace pada HR sama, PB), Tab `Profil` (Zone Model, Threshold recalculation, Gear, Impor File). | Fitur MVP 100% lengkap di Android. |
| **M6: Uji Lapangan & Beta Komunitas** | Pengujian nyata lari dengan Huawei Watch Fit 4 + validasi 5 hipotesis (PRD §8), optimasi performa, rilis APK / Play Store Internal Testing untuk teman komunitas. | MVP tervalidasi; siap melangkah ke Fase 1.5 (OAuth 2.0 / iOS) dan Fase 2 (Web Vue 3). |
