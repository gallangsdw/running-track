# Running Track

> *"Build by runner for runners"*  
> Konsep Inti: *"Dampak, bukan sekadar data."*

**Running Track** adalah aplikasi *companion* pasca-lari untuk pelari rekreasional berbasis data pengguna smartwatch Huawei (target awal: Huawei Watch Fit 4 + Samsung Galaxy S25 FE), terintegrasi melalui **Intervals.icu** dan impor file aktivitas (`.fit`, `.tcx`, `.gpx`, `.zip`).

## Arsitektur & Stack
- **Mobile (Fase 1):** Flutter (Dart), Riverpod, Drift (SQLite), `CustomPainter`, MapLibre GL
- **Backend & Analysis Engine:** NestJS (Fastify adapter), TypeScript, Drizzle ORM, PostgreSQL (Neon), Cloudflare R2
- **Web Companion (Fase 2):** Vue 3, TypeScript, Vite, Apache ECharts, MapLibre GL JS

## Struktur Monorepo
- `backend/` — NestJS Modular Monolith & Pure TS Metrics/Impact/Plan Engine
- `mobile/` — Aplikasi mobile Flutter (Android MVP, siap iOS Fase 1.5)
- `web/` — Web companion ala Intervals.icu (Fase 2, menyusul)

## Menjalankan Secara Lokal

### Backend (`backend/`)
```bash
cd backend
cp .env.example .env    # isi DATABASE_URL Neon & secrets lokal
pnpm install
pnpm db:migrate         # jalankan migrasi Drizzle ke PostgreSQL
pnpm dev                # jalan di http://localhost:3000/api/v1 (Swagger: /api/docs)
```

Perintah verifikasi:
```bash
pnpm typecheck && pnpm test && pnpm build
```

### Mobile (`mobile/`)
```bash
cd mobile
flutter pub get
flutter run             # jalankan ke perangkat Android (USB Debugging aktif)
```

Perintah verifikasi:
```bash
flutter analyze && flutter test
```

## Dokumen Proyek
- [Running_Track_PRD.md](./Running_Track_PRD.md) — Product Requirements Document & Matriks Ketersediaan Data
- [Running_Track_TRD.md](./Running_Track_TRD.md) — Technical Requirements Document (Arsitektur, Rumus Metrik, DB, API)
- [Running_Track_UIUX_Document.md](./Running_Track_UIUX_Document.md) — Spesifikasi UI/UX & Wireframe
- [brainstorming_summary.md](./brainstorming_summary.md) — Ringkasan Design Thinking
- [style_tile.html](./style_tile.html) — Design System Tokens (Dark-first, Calm Data)
