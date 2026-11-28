# Running Track – Dokumen UI/UX

| | |
|---|---|
| **Versi** | 1.0 (draft, pra-diskusi teknis) |
| **Tanggal** | 25 Nov 2026 |
| **Status** | Riset & desain konsep selesai; wireframe v1 menunggu revisi |
| **Wireframe** | [Figma – Running Track Wireframe](https://www.figma.com/design/42UCORZmfpgY38iy21UYCw) |
| **Aset lain** | `style_tile.html`, `brainstorming_summary.md` |

## Daftar Isi
1. Ringkasan Produk
2. Riset Pengguna
3. Problem Statement
4. Prinsip Desain
5. Information Architecture
6. Mode Aplikasi
7. User Flow
8. Spesifikasi Layar
9. Aturan Fungsional (UX Rules)
10. Design System
11. Cakupan MVP
12. Backlog Revisi Wireframe
13. Rencana Validasi
14. Open Questions (Diskusi Teknis)

---

## 1. Ringkasan Produk
**Running Track** adalah aplikasi *companion* pasca-lari untuk pelari rekreasional yang memakai jam Huawei. Aplikasi **tidak melacak lari**; ia menganalisis data, menjelaskan **dampak** tiap lari, dan membantu menyusun program latihan.

**Tagline konsep:** *"Dampak, bukan sekadar data."*
Tiap lari menjawab tiga hal: **apa yang terjadi → apa dampaknya → apa selanjutnya.**

## 2. Riset Pengguna
### 2.1 Persona
| Atribut | Deskripsi |
|---|---|
| Profil | Pelari rekreasional berbasis data |
| Frekuensi | 3–5 lari/minggu (5 saat peak) |
| Tujuan | Menyiapkan event/race |
| Perangkat & app | Jam Huawei, Huawei Health, Intervals.icu, Strava |
| Momen pakai | **Setelah lari**; sebelum/saat lari fokus ke jam |

### 2.2 Pain Point
| # | Pain point |
|---|---|
| P1 | Sulit menyusun program latihan terstruktur |
| P2 | Tampilan Huawei Health kurang nyaman; Intervals.icu bagus tapi terlalu "web" |
| P3 | Butuh insight dampak dari setiap lari |
| P4 | Data tersebar di banyak aplikasi; ekosistem Huawei tertutup |

### 2.3 Yang Disukai dari Intervals.icu
- Grafik pace, HR, dan kebugaran
- Pilihan model zona (HR / pace)
- Pilihan metodologi training block

## 3. Problem Statement
> Bagaimana membantu pelari menyusun program terstruktur tanpa harus jadi ahli, menyajikan data selengkap Intervals.icu dalam pengalaman mobile, dan mengubah data mentah menjadi insight tentang dampak?

## 4. Prinsip Desain
1. **Dampak di atas data** – verdict/level dampak lebih dulu, angka mendukung.
2. **Grafik sebagai elemen utama** – pengguna menyukai data visual.
3. **Tenang & terbaca** – *dark-first, calm data*.
4. **Transparan** – setiap verdict bisa dijelaskan ("Kenapa?").
5. **Non-sosial** – tanpa feed, komunitas, atau gamifikasi.

## 5. Information Architecture
Navigasi bawah, 4 tab:

```mermaid
flowchart TD
  A[Running Track] --> B[Beranda]
  A --> C[Plan]
  A --> D[Performa]
  A --> E[Profil]
  B --> B1[Tile status 2 kolom]
  B --> B2[Tile lebar per mode]
  B --> B3[Daftar aktivitas] --> B4[Detail Activity]
  C --> C1[Progres event]
  C --> C2[Kalender & sesi] --> C3[Detail Sesi]
  C --> C4[Riwayat race]
  C --> C5[Mode Jeda]
  C --> C6[Wizard Block]
  D --> D1[Fitness / Fatigue]
  D --> D2[Volume & intensitas]
  D --> D3[Pace pada HR sama]
  D --> D4[Rekor PB]
  E --> E1[Koneksi jam]
  E --> E2[Zone Model]
  E --> E3[Threshold]
  E --> E4[Gear]
  E --> E5[Preferensi]
```

| Tab | Isi |
|---|---|
| **Beranda** | Grid tile 2 kolom (Recovery time, Readiness, Training load, Sleep score; tanpa carousel), tile lebar yang berubah per mode, daftar aktivitas (lari terbaru = kartu besar) |
| **Plan** | Progres event, kalender & sesi, riwayat race, Jeda, Wizard Block |
| **Performa** | Kebugaran/kelelahan, volume, distribusi intensitas, pace pada HR sama, rekor PB |
| **Profil** | Koneksi jam, Zone Model, threshold, Gear (sepatu & pakaian), preferensi tile |

## 6. Mode Aplikasi
```mermaid
stateDiagram-v2
  [*] --> Free
  Free --> Training: Wizard Block
  Training --> Recovery: Event selesai
  Recovery --> Free
  Free --> Jeda: Cedera/sakit/sibuk
  Training --> Jeda
  Jeda --> Free
```
| Mode | Pemicu | Fokus UI |
|---|---|---|
| Free | Default, tanpa program | Riwayat & tren |
| Training | Wizard Block selesai | Progres event, sesi berikutnya |
| Recovery | Setelah event | Pemulihan, kembali ke Free |
| Jeda | Manual (cedera/sakit/sibuk) | Rencana dibekukan |

Perpindahan Free/Training bersifat otomatis.

## 7. User Flow
| Kode | Flow |
|---|---|
| a | Selesai lari → lihat dampak |
| b | Free → Training lewat Wizard Block |
| c | Lari di luar rencana |
| d | Ganti Zone Model |
| e | Mode Jeda |
| f | Race selesai → Recovery → Free |
| Onboarding | Login → hubungkan jam → impor **semua** riwayat (latar) → wizard zona → Beranda |

## 8. Spesifikasi Layar
Total 20 frame wireframe (390 px).

| Layar | Frame Figma | Tujuan | Elemen utama |
|---|---|---|---|
| Beranda Free | 2:2 | Gambaran kondisi & riwayat | Tile status, tile tren, daftar aktivitas |
| Beranda Training | 2:87 | Progres menuju event | Tile status, tile event/sesi berikutnya, daftar aktivitas |
| Detail Activity | 2:190 | Dampak & data lengkap satu lari | Jarak→pace→dampak, grafik pace/HR/elevasi, peta, zona, lap |
| Plan Free / Training | 4:2 / 4:45 | Kalender & program | Kalender, sesi, progres event |
| Detail Sesi | 4:121 | Isi satu sesi | Target pace/HR, catatan, gear sarankan |
| Performa Free / Training | 4:154 / 4:233 | Tren kebugaran | Fitness/fatigue, volume, distribusi intensitas, PB |
| Mode Jeda (sheet) | 4:325 | Jeda rencana | Alasan, durasi |
| Wizard Block 1–4 | 5:2, 5:51, 5:105, 5:152 | Membuat block | Event, metodologi, ringkasan |
| Profil | 5:201 | Pengaturan | Jam, Zone Model, Gear |
| Zone Model | 5:242 | Pilih model zona | Wizard + Advanced |
| Onboarding 1–4 | 5:297, 5:320, 5:348, 5:363 | Setup awal | Login, koneksi jam, impor, zona |

**Urutan baca kartu lari:** Jarak → Pace → Dampak.

## 9. Aturan Fungsional (UX Rules)
| Area | Aturan |
|---|---|
| Zona | Pace utama, HR pendamping. Threshold diinput pengguna |
| Model zona | % threshold pace, Daniels, berbasis event, HR |
| Metodologi | Default Threshold. Advanced: Polarized, Pyramidal, Norwegian (dengan peringatan), Daniels/VDOT, Base-building |
| Plan | Panduan & catatan pribadi, **tidak dikirim ke jam** |
| Dua lari sehari | Paling cocok tertaut ke sesi; lainnya "Tambahan" |
| Hari kosong | Tanya "skip atau belum tercatat?" |
| Pergeseran rencana | Langsung diterapkan, bisa dibatalkan |
| Tanpa data HR | Dampak dihitung dari pace, label "Perkiraan" |
| Gear | Sepatu & pakaian; saran pakaian per tipe sesi (Speed/Easy/Long); tanpa cuaca otomatis |

## 10. Design System
### 10.1 Arah Visual
Hibrida **dark-first, calm data**. Referensi: [style_tile.html](file:///Users/gallangsadewa/Documents/anti%20gravity%20project/running%20track/style_tile.html).

### 10.2 Tipografi
**Plus Jakarta Sans** (seluruh UI).

### 10.3 Warna
| Peran | Warna |
|---|---|
| Aksen utama | Hijau |
| Pace | Biru |
| Heart rate | Koral |
| Zona | Palet sejuk → hangat |
| Tema | Dark (utama), light (tersedia) |

### 10.4 Komponen yang perlu dibuat (Figma)
Tile status, tile lebar, chip (termasuk "Kenapa?"), kartu lari, indikator dampak, bottom sheet, tab bar, grafik (pace/HR/elevasi), baris sesi.

## 11. Cakupan MVP
| Termasuk | Di luar MVP |
|---|---|
| Jam Huawei, 4 tab, mode Free/Training/Jeda, Zone Model, Wizard Block, Gear sepatu/pakaian, impor semua riwayat | Jam non-Huawei, aksesori, cuaca otomatis, komunitas/gamifikasi |

## 12. Backlog Revisi Wireframe
Dikerjakan **setelah diskusi teknis**.

| # | Catatan review | Usulan | Status |
|---|---|---|---|
| 1 | Apakah ada AI insight tiap latihan? | Rule-based / LLM / hibrida | Terbuka (butuh keputusan teknis) |
| 2 | Chip "Kenapa?" tanpa tujuan | Bottom sheet penjelasan verdict (input & ambang) | Disetujui sebagai usulan |
| 3 | "Detail teknis" & "Penjelasan" tanpa tujuan | Expand inline: metrik lanjutan / glosarium | Disetujui sebagai usulan |
| 4 | Kartu lari terbaru fokus ke level dampak | Level + indikator ringkas; teks insight pindah ke Detail Activity | Disetujui |
| 5 | Detail Activity kurang rinci | Perkaya sesuai data Huawei yang tersedia | Menunggu daftar data |
| 6 | Detail & Performa kurang data-oriented | Tambah metrik, grafik, tabel | Menunggu daftar data |

Setelah itu: terapkan style tile, ubah elemen berulang jadi komponen, tambah prototype link.

## 13. Rencana Validasi
- Pengguna membuka app **setelah** lari, bukan sebelum.
- Level dampak & verdict dipercaya dan dipahami.
- Threshold sebagai default diterima pelari dengan tujuan berbeda.
- Pergeseran rencana otomatis tidak membingungkan.
- Pengguna mau mengisi gear & tag pakaian.

## 14. Open Questions (Diskusi Teknis)
> [!IMPORTANT]
> Ketersediaan data Huawei **belum terverifikasi** dan menentukan fitur yang mungkin.

**Akses data Huawei**
1. Cara tarik data: Health Kit/Health Service, ekspor file, atau via Strava/Intervals.icu? Batasan izin, kuota, review, ketersediaan di luar Tiongkok?
2. Data tersedia: GPS, HR, pace, cadence, elevasi per detik; lap; recovery time; training load; readiness; sleep score; HR istirahat; VO2max; estimasi threshold?
3. Kecepatan sinkron; ada notifikasi/webhook?
4. Data tidur/wellness bisa ditarik atau dihitung sendiri?

**Perhitungan & insight**
5. Insight dampak: rule-based, AI/LLM, atau hibrida (biaya, latensi, konsistensi, privasi, explainability)?
6. Metrik buatan sendiri: training load, fitness/fatigue (CTL/ATL), GAP, estimasi finish, estimasi threshold.
7. Pencocokan lari ke sesi & algoritma penyesuaian rencana.
8. Penyusunan block per metodologi & batas keamanan beban.

**Arsitektur & stack**
9. Platform: Android, iOS, atau lintas platform.
10. Penyimpanan: offline-first atau cloud; impor ribuan lari di latar.
11. Akun, sinkron, privasi data kesehatan.
12. Grafik interaktif (pace+HR+elevasi, scrubber, peta) di mobile.
13. Skala, biaya, kepatuhan data kesehatan.
