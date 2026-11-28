# Running Track – Ringkasan Brainstorming (Design Thinking)

Dokumen ini dibuat untuk dibawa ke diskusi teknis. Status: UI/UX brainstorming selesai, wireframe v1 sudah ada dan menunggu revisi setelah diskusi teknis.

- Wireframe Figma: https://www.figma.com/design/42UCORZmfpgY38iy21UYCw (file key `42UCORZmfpgY38iy21UYCw`)
- Style tile: `style_tile.html` (folder proyek)
- Dokumen IA dan wireframe teks: `information_architecture_v3_final.md`, `wireframes_v1.md` (folder artifact percakapan)

---
## 1. Empathize
**Pengguna:** pelari rekreasional berbasis data, lari 3–5 kali per minggu (5 saat peak), menyiapkan event.
**Perangkat dan alat:** jam Huawei, Huawei Health, Intervals.icu, Strava.
**Pola pemakaian kunci:** aplikasi dibuka **setelah lari**. Sebelum dan saat lari, fokus ada di jam. Maka aplikasi adalah companion analisis dan perencanaan, bukan pelacak.

**Pain point:**
- Sulit membuat program latihan terstruktur.
- Tampilan data Huawei Health kurang nyaman. Intervals.icu disukai tetapi terlalu web.
- Butuh insight dampak dari tiap lari.
- Data tersebar di beberapa aplikasi. Ekosistem Huawei tertutup.

**Yang disukai dari Intervals.icu:** grafik pace, HR, dan kebugaran; pilihan model zona (HR/pace); pilihan metodologi training block.

## 2. Define
- Pernyataan masalah (HMW): bagaimana membantu pelari menyusun program terstruktur tanpa jadi ahli; menyajikan data selengkap Intervals di mobile; dan mengubah data mentah jadi insight tentang dampak.
- Dua keadaan pengguna harus terlayani: **Free** (lari tanpa program) dan **Training** (menuju event).
- Fokus metodologi awal: **Threshold**. Zona utama: **pace**, HR sebagai pendamping.

## 3. Ideate (keputusan terkunci)
**Konsep:** "Dampak, bukan sekadar data". Tiap lari menjawab: apa yang terjadi, apa dampaknya, apa selanjutnya.

| Area | Keputusan |
|---|---|
| Mode | Free dan Training, otomatis. Wizard Block mengubah Free → Training. Setelah event: recovery lalu kembali ke Free. Mode Jeda untuk cedera/sakit/sibuk |
| Navigasi | 4 tab: **Beranda, Plan, Performa, Profil** |
| Beranda | Grid tile 2 kolom (tanpa carousel): Recovery time, Readiness, Training load, Sleep score. Tile lebar berubah per mode. Lalu daftar aktivitas (lari terbaru kartu besar). Bukan sosial |
| Urutan baca kartu lari | Jarak → pace → dampak |
| Zona | Model dapat dipilih (% threshold pace, Daniels, berbasis event, HR). Wizard + Advanced. Pengguna sudah tahu threshold-nya |
| Metodologi block | Default Threshold. Advanced: Polarized, Pyramidal, Norwegian (dengan peringatan), Daniels/VDOT, Base-building |
| Plan | Panduan dan catatan pribadi, **tidak dikirim ke jam**. Progres event dan riwayat race ada di Plan |
| Performa | Kebugaran/kelelahan, volume, distribusi intensitas, tren pace pada HR sama, rekor PB |
| Profil | Koneksi jam, Zone Model, threshold, Gear, preferensi tile |
| Gear | Sepatu dan pakaian saja. Saran pakaian berdasarkan tipe sesi (Speed/Easy/Long), tanpa cuaca otomatis di MVP |
| Aturan sesi | Dua lari sehari pada satu sesi: yang paling cocok tertaut, sisanya "Tambahan". Hari kosong: tanya "skip atau belum tercatat?". Pergeseran rencana langsung diterapkan, bisa dibatalkan |
| Tanpa data HR | Dampak dihitung dari pace, diberi label "Perkiraan" |
| Onboarding | Login → hubungkan jam → impor **semua** riwayat (di latar) → wizard zona → Beranda |
| Di luar MVP | Jam non-Huawei, aksesori, cuaca otomatis, komunitas/gamifikasi |

## 4. Prototype
- **IA v3 final** dan **user flow** (a–f dan onboarding): selesai lari → lihat dampak; Free → Training lewat wizard; lari di luar rencana; ganti Zone Model; mode Jeda; race selesai → recovery → Free.
- **Wireframe Figma v1:** 20 frame (Beranda Free/Training, Detail Activity, Plan Free/Training, Detail Sesi, Performa Free/Training, Mode Jeda, Wizard 1–4, Profil, Zone Model, Onboarding 1–4). Low-fidelity, grafik masih placeholder.
- **Visual direction:** hibrida "dark-first, calm data". Font Plus Jakarta Sans. Aksen hijau. Aturan warna: pace biru, HR koral, zona palet sejuk→hangat. Grafik adalah elemen utama.

## 5. Hasil review wireframe (backlog revisi, dikerjakan setelah diskusi teknis)
| # | Catatan | Status |
|---|---|---|
| 1 | Kartu dampak: apakah ada AI insight tiap latihan? | Belum diputuskan (lihat bagian 7) |
| 2 | Chip "Kenapa?" belum punya tujuan | Usulan: bottom sheet penjelasan verdict (input yang dipakai, ambang) |
| 3 | Tombol "Detail teknis" dan "Penjelasan" belum punya tujuan | Usulan: bagian yang terbuka inline. Detail teknis = metrik lanjutan; Penjelasan = glosarium istilah |
| 4 | Bagian dampak di kartu lari terbaru harus fokus ke **level dampak**, bukan isi teks insight | Revisi kartu Beranda: tampilkan level + indikator ringkas saja, teks insight pindah ke Detail Activity |
| 5 | Detail Activity perlu lebih rinci | Menunggu daftar data yang bisa ditarik dari Huawei |
| 6 | Detail Activity dan Performa kurang data-oriented | Tambah metrik, grafik, dan tabel setelah ketersediaan data jelas |

## 6. Test (asumsi yang perlu divalidasi dengan pelari lain)
- Pengguna benar-benar membuka aplikasi setelah lari, bukan sebelumnya.
- Level dampak dan verdict dipercaya dan dipahami.
- Rekomendasi Threshold sebagai default diterima pelari dengan tujuan berbeda.
- Pergeseran rencana otomatis tidak membingungkan.
- Pengguna mau mengisi gear dan tag pakaian.

## 7. Pertanyaan untuk diskusi teknis
**Akses data Huawei (kritis; menentukan fitur):**
1. Cara menarik data: Huawei Health Kit / Health Service, ekspor file, atau lewat Strava/Intervals.icu? Apa batasannya (izin, kuota, review aplikasi, ketersediaan di luar Tiongkok)?
2. Data apa yang tersedia: lari (GPS, HR, pace, cadence, elevasi per detik), lap/interval, recovery time, training load/index, readiness, sleep score, HR istirahat, VO2max, estimasi threshold?
3. Seberapa cepat sinkron, dan apakah ada notifikasi atau webhook setelah lari selesai?
4. Apakah data tidur dan wellness bisa ditarik, atau perlu dihitung sendiri?

**Perhitungan dan insight:**
5. Insight dampak: aturan/rumus (rule-based, mis. waktu di zona, drift, load) atau model AI/LLM, atau hibrida? Pertimbangkan biaya, latensi, konsistensi, privasi, dan kemampuan menjelaskan alasan.
6. Metrik buatan sendiri: training load, kebugaran/kelelahan (ala CTL/ATL), GAP, estimasi finish, estimasi threshold dari riwayat.
7. Pencocokan lari ke sesi rencana dan algoritma penyesuaian rencana.
8. Penyusunan block per metodologi dan batas keamanan beban.

**Arsitektur dan stack:**
9. Platform: Android, iOS, atau lintas platform? Mengingat jam Huawei, apakah ada kendala di salah satu platform?
10. Penyimpanan: offline-first atau cloud? Impor semua riwayat (ratusan sampai ribuan lari) perlu proses latar.
11. Akun, sinkron antar perangkat, dan privasi data kesehatan.
12. Komponen grafik interaktif (pace + HR + elevasi dengan scrubber dan peta) di mobile.
13. Pengguna lain: skala, biaya, dan kepatuhan data kesehatan.

## 8. Cara melanjutkan
1. Bawa bagian 7 ke sesi teknis (model disarankan: Gemini 4 Argon Medium atau Claude Sonnet 5.5 High).
2. Kirim daftar data Huawei yang bisa ditarik kembali ke sesi UI/UX.
3. Revisi wireframe (backlog bagian 5), lalu terapkan style tile dan jadikan komponen Figma.
