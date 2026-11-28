# DESIGN.md — The PAMs (UNPAM Mobile) Design System Specification

> **Document Purpose**: Authoritative, production-grade design system specification optimized for **Google Stitch** (`stitch.withgoogle.com`) and cross-platform UI generation.
> **Application**: **The PAMs** — *Portal Perkuliahan & Akademik Terpadu Universitas Pamulang*
> **Version Reference**: `1.0.64+64` (Flutter 3 / Dart 3, Customized Material 3)
> **Platforms**: Android Mobile (primary `< 600dp`), Tablet / Foldable (`600–899dp`), Desktop / Wide (`>= 900dp`)
> **UI Copy Language**: Bahasa Indonesia (friendly, direct, sentence-case, zero technical jargon)

---

## 1. Product Identity, Target Users & Design Principles

### 1.1 Product Purpose & Persona
**The PAMs** unifies three university portals (**Satu UNPAM SSO**, **My UNPAM Academic Portal**, and **Mentari E-Learning LMS**) plus a multi-provider **AI Study Assistant** into a single native mobile experience for Universitas Pamulang students (including *Reguler A/B* and working *Reguler C* evening/weekend students).

Students open the app in short, high-intent bursts: checking today's class room, tracking attendance (`P01–P14`), completing Mentari 4-step modules (*Pretest → Forum Diskusi → Posttest → Kuesioner*), inspecting GPA/KHS/tuition bills, or showing their Digital Student ID Card (**KTM**).

### 1.2 Core Design Principles
1. **Clean Soft-Elevated Academic**: Calm, low-contrast cool-alabaster canvas (`#F4F6FA`) paired with crisp white hairline-bordered cards (`#FFFFFF` + `1px #E6ECF5`) and ultra-subtle diffuse shadows. Never visually noisy, never default Material 3 lavender/tonal mud.
2. **Single-Focal Visual Boldness**: Spend visual boldness strictly in **Royal Cobalt** (`#355CEB` → `#2845C7`) curved headers, hero KPI summary cards, and the elevated circular active tab button. Secondary content stays serene and scannable.
3. **Full Dual-Theme Parity**: Light Mode and Dark Mode (`#0B1120` deep midnight navy, never pure `#000000`) share identical visual hierarchy and semantic token mapping via `AppColorTokens`.
4. **Lottie-First Feedback (Zero Generic Spinners)**: Every loading indicator, pull-to-refresh gesture, empty state, maintenance alert, AI thinking overlay, and top floating toast uses purposeful Lottie animations or shimmer skeletons.
5. **Human Indonesian Microcopy**: Every empty state, loading state, and error state explains *what* is happening in warm, plain Indonesian (e.g., *"Memuat biodata mahasiswa..."*, *"Belum ada catatan log bimbingan."*).

---

## 2. Complete Color System & CSS Variable Reference

All UI surfaces read strictly from `AppColorTokens` (`ThemeExtension`). No hardcoded ad-hoc hex values in leaf widgets.

### 2.1 CSS Variables (Direct Reference for Google Stitch)

```css
:root {
  /* Light Mode — Clean Soft-Elevated Academic */
  --color-canvas: #F4F6FA;
  --color-surface: #FFFFFF;
  --color-surface-alt: #EEF2F8;
  --color-border: #E6ECF5;
  --color-text-primary: #0F172A;
  --color-text-muted: #64748B;
  --color-accent: #355CEB;
  --color-accent-deep: #2845C7;
  --color-accent-muted: #EBF0FF;

  /* Semantic Shared */
  --color-success: #10B981;
  --color-warning: #D97706;
  --color-warning-soft: #FEF3C7;
  --color-danger: #EF4444;

  /* Header & Hero Gradients (Light) */
  --gradient-header: linear-gradient(135deg, #355CEB 0%, #2845C7 100%);
  --gradient-hero: linear-gradient(135deg, #355CEB 0%, #2845C7 100%);

  /* Shadows (Light) */
  --shadow-card: 0 4px 12px rgba(15, 23, 42, 0.04);
  --shadow-hero: 0 6px 16px rgba(40, 69, 199, 0.24);
  --shadow-bottom-nav: 0 -4px 16px rgba(15, 23, 42, 0.06);
  --shadow-nav-fab: 0 4px 12px rgba(53, 92, 235, 0.32);
}

[data-theme="dark"] {
  /* Dark Mode — Deep Midnight Navy */
  --color-canvas: #0B1120;
  --color-surface: #131D31;
  --color-surface-alt: #1A2740;
  --color-border: #22314E;
  --color-text-primary: #F8FAFC;
  --color-text-muted: #94A3B8;
  --color-accent: #4E7BFF;
  --color-accent-deep: #2845C7;
  --color-accent-muted: #1E2E5C;

  /* Header & Hero Gradients (Dark) */
  --gradient-header: linear-gradient(135deg, #162454 0%, #1E3A8A 100%);
  --gradient-hero: linear-gradient(135deg, #1A2D6B 0%, #2845C7 100%);

  /* Shadows (Dark) */
  --shadow-card: 0 4px 12px rgba(0, 0, 0, 0.24);
  --shadow-hero: 0 6px 16px rgba(40, 69, 199, 0.28);
  --shadow-bottom-nav: 0 -4px 16px rgba(0, 0, 0, 0.36);
  --shadow-nav-fab: 0 4px 12px rgba(78, 123, 255, 0.42);
}
```

### 2.2 Role-Based Color Token Table

| Token | Light Mode | Dark Mode | Functional Role |
| :--- | :--- | :--- | :--- |
| `canvas` | `#F4F6FA` (Cool Alabaster) | `#0B1120` (Midnight Navy) | Root scaffold & scroll background |
| `surface` | `#FFFFFF` (Pure White) | `#131D31` (Slate Navy) | Cards, bottom nav, bottom sheets, dialogs |
| `surfaceAlt` | `#EEF2F8` (Ice Mist) | `#1A2740` (Elevated Navy) | TextField fill, nested boxes, progress tracks, inactive chips |
| `border` | `#E6ECF5` (Cool Hairline) | `#22314E` (Navy Hairline) | `1px` card outlines, dividers, secondary button borders |
| `textPrimary` | `#0F172A` (Slate 900) | `#F8FAFC` (Slate 50) | Headings, titles, primary numbers, body values |
| `textMuted` | `#64748B` (Slate 500) | `#94A3B8` (Slate 400) | Subtitles, metadata, timestamps, inactive nav icons |
| `accent` | `#355CEB` (Royal Cobalt) | `#4E7BFF` (Electric Cobalt) | Primary buttons, active tab FAB, links, focus ring |
| `accentMuted` | `#EBF0FF` (Cobalt Wash) | `#1E2E5C` (Deep Cobalt Tint) | Tag pills, icon badges, selected rail indicators |

### 2.3 Semantic & Status Palette

| Status | Hex | Badge Fill | Usage |
| :--- | :--- | :--- | :--- |
| **Success / Verified** | `#10B981` | `rgba(16, 185, 129, 0.14)` | `HADIR`, PMB *Berkas sudah sesuai*, Telegram *OK*, paid tuition, passed grade |
| **Warning / Pending** | `#D97706` | `rgba(217, 119, 6, 0.15)` / `#FEF3C7` | `BELUM` attendance, GPA star icon, pending approval, mid-tier attendance `50–74%` (`#F59E0B`) |
| **Danger / Error** | `#EF4444` | `rgba(239, 68, 68, 0.14)` | `ALPA` attendance, `< 50%` attendance bar, error toast, destructive confirm |
| **Hero Dot — Present** | `#4ADE80` | Solid `8px` dot | Present stat indicator inside Royal Cobalt attendance hero card |
| **Hero Dot — Absent** | `#F87171` | Solid `8px` dot | Absent stat indicator inside Royal Cobalt attendance hero card |
| **Hero Dot — Upcoming** | `#FBBF24` | Solid `8px` dot | Upcoming stat indicator inside Royal Cobalt attendance hero card |

### 2.4 Quick Menu Squircle Accent Palette (Exact 10 Feature Tints)

Used in `GlassAppIconBadge` on the Home Dashboard (`11%` fill / `16%` border in Light; `18%` fill / `28%` border in Dark):

| # | Menu Label | Material Icon | Tint Hex | Color Name |
| :---: | :--- | :--- | :--- | :--- |
| 1 | Rencana Studi | `edit_note_rounded` | `#355CEB` | Royal Cobalt |
| 2 | Hasil Studi | `bar_chart_rounded` | `#0284C7` | Sky Cerulean |
| 3 | Kartu Ujian | `badge_outlined` | `#059669` | Emerald Teal |
| 4 | Mentari | `wb_sunny_rounded` | `#EA580C` | Solar Orange |
| 5 | Event & Info | `campaign_rounded` | `#7C3AED` | Campus Violet |
| 6 | Keuangan | `account_balance_wallet_outlined` | `#DB2777` | Rose Magenta |
| 7 | Sertifikat | `workspace_premium_outlined` | `#0891B2` | Ocean Cyan |
| 8 | AI Assistant | `auto_awesome_rounded` | `#D97706` | Academic Gold |
| 9 | Aplikasi Web | `language_rounded` | `#4F46E5` | Deep Indigo |
| 10 | Menu Lainnya | `grid_view_rounded` | `#475569` | Neutral Slate |

---

## 3. Typography System

- **Primary Typeface**: `Plus Jakarta Sans` (bundled locally in `assets/fonts/` with weights `400`, `500`, `600`, `700`, `800`).
- **Monospace Typeface**: System `monospace` strictly for `NIM` (`241011750041`), course codes (`22SIF0242`), `NIDN`, barcode snippets, and code screenshots/blocks in Forum Diskusi.
- **Forbidden Fonts**: Never substitute `Inter`, `Roboto`, `Arial`, or `Helvetica` as primary UI font.

### 3.1 Type Scale

| Role | Size | Weight | Letter Spacing | Line Height | Example Indonesian UI Copy |
| :--- | :---: | :---: | :---: | :---: | :--- |
| **KPI Hero Number** | `22px` | `800` | `-0.2px` | `1.1` | `92%`, `3.77`, `Rp 1.200.000` |
| **Curved Header Title** | `20px` | `800` | `-0.3px` | `1.2` | `Presensi dan Jadwal`, `Profil Mahasiswa` |
| **AppBar / Profile Name** | `18px` | `800` | `-0.25px` | `1.25` | `DIMAS ALFA PRATAMA` |
| **Hero Card Title** | `16.5px` | `800` | `0.2px` | `1.25` | `Ringkasan Kehadiran` |
| **Section Heading** | `14.5–15px` | `800` | `0` | `1.3` | `Eksplorasi Tugas Akhir & Pembimbing` |
| **Primary Button** | `14px` | `700` | `-0.1px` | `1.2` | `Masuk Satu UNPAM (SSO)` |
| **Card Title** | `13.5–14px` | `700–800` | `0` | `1.35` | `MOBILE PROGRAMMING` |
| **Body / Biodata Value** | `13px` | `500–600` | `0` | `1.4` | `Semester 4 dari 14 • Sisa 10 semester` |
| **Subtitle / Metadata** | `12–12.5px` | `500–600` | `0` | `1.35` | `Semester GANJIL 2026/2027` |
| **Micro Badge / Nav Label** | `10.5–11.5px` | `600–700` | `-0.1px` | `1.2` | `HADIR`, `2 SKS`, `04SIFE001`, `E-Learning` |

---

## 4. Spacing, Radius, Border & Elevation System

### 4.1 Spacing Scale (`4px` Base)
- `4px` / `6px`: Tight badge gaps, icon-to-text spacing inside pills.
- `8px`: Gap between section heading and its card, spacing between stacked compact tiles.
- `10px` / `12px`: Grid row/column gaps, standard spacing between cards in lists.
- `14px` / `16px`: Standard internal card padding, mobile horizontal page margin (`16px`).
- `18px` / `20px`: Gap between major page sections, tablet horizontal padding (`20px`).
- `24px`: Desktop horizontal padding, modal/sheet internal header padding.
- `28px` / `32px`: Bottom scroll safe breathing room.

### 4.2 Border Radius Map (Purpose-Driven — Never Uniform)
- `6px`: Linear progress bars (`LinearProgressIndicator`).
- `8px` – `10px`: Status badges (`HADIR`, `SKS`, class tag), nested comment boxes, choice chips.
- `12px`: Inner dark translucent info strip inside Royal Cobalt hero cards, icon square containers (`42×42px`).
- `14px`: Primary/Outlined buttons, TextFields, `GlassAppIconBadge` squircle (`50×50`, `28%` radius), compact tiles.
- `16px`: Secondary/metric `LiquidGlassSurface` cards, compact containers.
- `18px`: Default `LiquidGlassSurface` & `CardTheme`, Royal Cobalt hero summary cards, attendance accordions.
- `20px`: Featured highlight cards (e.g., KTM preview container).
- `22px`: Modal dialogs (`DialogThemeData`).
- `24px`: `CampusCurvedHeader` bottom corners & `BottomSheetThemeData` top corners.
- `99px` / `Circle`: Full pills (degree badge `S1`), avatars, floating active nav button (`46×46`).

---

## 5. Navigation Architecture

### 5.1 Mobile Bottom Navigation (`PortalBottomNav`, `< 600dp`)
A signature docked bottom navigation bar with an elevated floating circular active button:
- **Bar Dimensions**: Height `66px` + system bottom safe inset.
- **Surface**: `surface` background, `1px solid border` top edge, upward shadow `0 -4px 16px` (`#0F172A @ 6%` light / `#000000 @ 36%` dark).
- **5 Fixed Tabs**:
  1. `Home` — `home_outlined` / `home_rounded`
  2. `Jadwal` — `calendar_today_outlined` / `calendar_today_rounded`
  3. `Presensi` — `fingerprint_rounded` / `fingerprint_rounded`
  4. `E-Learning` — `school_outlined` / `school_rounded`
  5. `Profile` — `person_outline_rounded` / `person_rounded`
- **Active Tab Visual**:
  - Floating circle `46×46px` protruding above the top edge (`top: -15px`).
  - Fill: `accent` (`#355CEB` light / `#4E7BFF` dark), `3px` outer ring in `surface`, cobalt glow shadow `0 4px 12px` (`32%` light / `42%` dark).
  - White `22px` filled icon centered inside.
  - Scale-in spring animation: `0.88 → 1.0` over `200ms` (`Curves.easeOutCubic`) + `HapticFeedback.selectionClick()`.
  - Label below (`10.5px Bold`, `accent` color, `bottom: 8px`).
- **Inactive Tab Visual**: `22px` outline icon in `textMuted` + `4px` gap + `10.5px Medium` label in `textMuted`.

### 5.2 Tablet & Desktop Navigation (`NavigationRail`, `>= 600dp`)
- Docked left vertical rail on `surface` background, `accentMuted` pill indicator, `22px` icons, `12px` labels (`Bold` selected / `Medium` unselected).

---

## 6. Pixel-Level Component Library Specifications

### 6.1 `CampusCurvedHeader`
- **Geometry**: Full width, bottom corners `24px`, top padding `statusBar + 12px`, bottom padding `20px` (`16px` if `bottom` widget is present), left padding `20px` (`8px` if back button shown), right padding `10px`.
- **Visual**: Royal Cobalt diagonal gradient + `_HeaderGeometricAccentPainter` (soft translucent geometric diagonal ribbons in top-right).
- **Slots**: Optional `arrow_back_rounded` (`22px white`) → `title` (`20px ExtraBold white`) + optional `subtitle` (`12.5px white @ 80%`) → custom `actions` → Dark/Light toggle (`light_mode_rounded` / `dark_mode_outlined`, `21px white`).

### 6.2 `LiquidGlassSurface`
- Container with `surface` fill, `1px solid border`, `borderRadius: 18` (default), `0 4px 12px` subtle shadow.
- Used as the universal building block for metric tiles, biodata groups, attendance accordions, research cards, and finance summaries.

### 6.3 Hero Summary Cards (Profile, Attendance, Thesis, Finance)
- Rounded `18px` Royal Cobalt gradient container (`#355CEB → #2845C7` light / `#1A2D6B → #2845C7` dark) with soft cobalt shadow (`0 6px 16px`, `22–28%` opacity).
- Contains an inner translucent dark-glass strip (`rgba(0, 0, 0, 0.15–0.16)`, radius `12px`, padding `12px × 10px`) for secondary stats (e.g., *Kelas | Shift | Status* or *Hadir | Absen | Belum*) separated by `1px × 24px` white `@ 20%` vertical dividers.

### 6.4 `StudentKtmCard` (Official Digital Student ID Card)
- **Exact Aspect Ratio**: ISO ID-1 `340 × 214` (`1.586:1`) inside `FittedBox` for crisp scaling from `68px` thumbnail to `3x` PNG export.
- **Base Surface**: Pearl white `#F6F8FB`, border `#CBD5E1` (`1px` full / `0.6px` compact), radius `15px` (`8px` compact), shadow `0 6px 18px rgba(0,0,0,0.14)`.
- **Artwork**: Custom vector painter with subtle Indonesian map watermark + official UNPAM blue-and-gold bottom wave ribbons.
- **Layout**: Top-left circular UNPAM crest (`40×40`) + `UNIVERSITAS PAMULANG` header; left-center uppercase `NIM` (monospace), full name, and `PRODI + JENJANG`; right side 3:4 student portrait photo (or initials fallback).

### 6.5 `ThePamsToast` (Top Floating Notification)
- Rendered via root `OverlayEntry` pinned to the top safe area (never bottom SnackBar, so it never collides with keyboards, forum reply bars, or bottom navigation).
- **Motion**: Slides down from `Offset(0, -1.1)` to `Offset.zero` + fade-in over `240ms` (`Curves.easeOutCubic`).
- **Variants**:
  - `success`: `#10B981` accent, `check_blue.json` Lottie, `2800ms`.
  - `error`: `#EF4444` accent, `warning.lottie`, `3400ms`.
  - `info`: `#355CEB` accent, `notification.lottie`, `2600ms`.

### 6.6 AI Attribution Badge & Thinking Overlay
- **AI Thinking Overlay (`ThePamsAiThinkingOverlay`)**: Centered frosted modal card with `ai_thinking.lottie`, explicit step text (e.g., *"AI sedang menyusun jawaban diskusi..."*), and cancel option.
- **AI Attribution Pill**: Subtle pill badge shown on Forum Diskusi draft, Pretest, and Posttest results displaying the actual responding AI provider (e.g., *"Dijawab oleh Gemini 2.5 Flash"* / *"Groq Llama"* / *"OpenRouter"*).

### 6.7 Interactive States Matrix
Every data-driven component MUST explicitly design all 5 states:
1. **Loading**: `ShimmerSkeletonList` (matching exact card silhouette) or `ThePamsLottieLoader` with explicit Indonesian label (*"Memuat data tugas akhir..."*).
2. **Empty**: Centered `LiquidGlassSurface` with `empty.lottie` (`110–140px`) + clear explanation + helpful action when applicable.
3. **Error**: `error_404.json` or `warning.lottie` + friendly Indonesian message + primary **Coba Lagi** button.
4. **Offline / Session Expired**: `offline.lottie` + **Login Satu UNPAM** & **Muat Ulang** dual action buttons.
5. **Unavailable / SSO-Only Portal**: Centered `FeatureUnavailableDialog` (`22px` radius) with `under_maintenance.json` Lottie + plain Indonesian explanation.

---

## 7. Motion, Transitions & 20-Asset Lottie System

- **Page Transitions**: iOS-style horizontal slide (`CupertinoPageTransitionsBuilder`) across Android & iOS for fluid spatial continuity.
- **Pull-to-Refresh (`ThePamsRefreshIndicator`)**: Custom Lottie refresh header (`refresh.lottie`) replacing default Material `RefreshIndicator` app-wide.
- **No Ambient Motion**: Animations only answer user actions or communicate active loading/state transitions.

### Complete 20-Asset Lottie Mapping

| Asset File | Format | Semantic Use Case |
| :--- | :---: | :--- |
| `run_rex.json` | JSON | Primary playful content & meeting loader |
| `under_maintenance.json` | JSON | Centered dialog for SSO-only / unavailable portals |
| `error_404.json` | JSON | Network/API error states |
| `check_blue.json` | JSON | Success toast, completed verification |
| `refresh.lottie` | dotLottie | Pull-to-refresh & list refresh loader |
| `ai_thinking.lottie` | dotLottie | AI Assistant, Forum AI draft, Quiz AI Auto-Solve overlay |
| `empty.lottie` | dotLottie | Empty lists, empty search results |
| `offline.lottie` | dotLottie | Offline / no connection state |
| `warning.lottie` | dotLottie | Error toast, validation warnings |
| `celebration.lottie` | dotLottie | Quiz completion / milestone celebration |
| `unduh_pdf.lottie` | dotLottie | PDF download (KRS, Transkrip, Jadwal, KTM export) |
| `upload.lottie` | dotLottie | File / image / code-screenshot upload |
| `submit.lottie` | dotLottie | Forum reply & assignment submission |
| `delete.lottie` | dotLottie | Delete reply / clear data feedback |
| `edit.lottie` | dotLottie | Edit forum reply feedback |
| `login.lottie` | dotLottie | SSO login & session handoff |
| `fingerprint.lottie` | dotLottie | Biometric vault unlock |
| `permission.lottie` | dotLottie | Onboarding permission gate |
| `notification.lottie` | dotLottie | Info toast & deadline reminder bell |
| `update_app.lottie` | dotLottie | In-app update dialog |

---

## 8. Responsive Layout & Breakpoints (`AppBreakpoints`)

| Breakpoint | Width | Horizontal Padding | Max Content Width | Navigation | Quick Menu Columns | Card List Columns |
| :--- | :---: | :---: | :---: | :--- | :---: | :---: |
| **Compact (Phone)** | `< 600dp` | `16px` | `100%` | `PortalBottomNav` (`66px`) | `5` (`4` if `<330dp`) | `1` |
| **Medium (Tablet)** | `600 – 899dp` | `20px` | `840dp` (centered) | `NavigationRail` | `6` | `2` |
| **Expanded (Desktop)** | `>= 900dp` | `24px` | `1120dp` (centered) | `NavigationRail` | `8` | `2` (`3` if `>=1040dp`) |

---

## 9. Detailed Screen Blueprints (Primary Screens)

### 9.1 Home Dashboard (`home_dashboard_screen.dart`)
```text
+--------------------------------------------------+
| [Royal Cobalt Curved Header — 24px bottom r]     |
| (Avatar 42px) Halo, Dimas!         [Bell] [Sun]  |
| 241011750041 • 04SIFE001                         |
+--------------------------------------------------+
  [ Weather Card — Pamulang Barat • 30°C • 3 slots ]

  Layanan Akademik
  [Rencana] [Hasil] [Kartu] [Mentari] [Event]      <- 5-col GlassAppIconBadge
  [Keuangan][Sertif][AI   ] [WebApps] [Lain ]      <- 50x50 pastel squircles

  Progres Perkuliahan Mentari          [Lihat Semua]
  +------------------------------------------------+
  | MOBILE PROGRAMMING             [Pertemuan 08]  |
  | ✓ Pretest  ✓ Forum  ○ Posttest  ○ Kuesioner    |
  | [==== 50% Progress Bar ====]     [Lanjutkan ->]|
  +------------------------------------------------+
+--------------------------------------------------+
|  Home   Jadwal   ((Presensi))  E-Learning Profile|
+--------------------------------------------------+
```

### 9.2 Presensi & Jadwal (`attendance_screen.dart`)
```text
+--------------------------------------------------+
| Presensi dan Jadwal                        [Sun] |
| Semester GANJIL 2026/2027  (from /semester-aktif)|
+--------------------------------------------------+
  +------------------------------------------------+
  | [Royal Cobalt Hero Card]                       |
  | Ringkasan Kehadiran                       88%  |
  | 44 dari 50 pertemuan tercatat hadir            |
  | [============== White Progress ==============] |
  | [ ● Hadir 44    ● Absen 2    ● Belum 4       ] |
  +------------------------------------------------+

  +------------------------------------------------+
  | [Icon] MOBILE PROGRAMMING                  [v] |
  | [04SIFE001] [2 SKS]                            |
  | [======== Green Bar >=75% ========]     12/14  |
  | ---------------------------------------------- |
  | [P01] E-LEARNING • 02 Mar - 08 Mar    [HADIR]  |
  | [P02] TATAP MUKA • 07.40 - 09.20      [BELUM]  |
  +------------------------------------------------+
```

### 9.3 Profil & Akademik Hub (`academic_hub_screen.dart`)
```text
+--------------------------------------------------+
| [Royal Cobalt Curved Banner]               [Sun] |
|                                                  |
|                 ( 94px Avatar )                  |
|                   [✓ / ↻]  <- Tap to refresh/CF  |
+--------------------------------------------------+
                 DIMAS ALFA PRATAMA
              241011750041 • 04SIFE001
             [ SISTEM INFORMASI S1 ]

  +------------------------------------------------+
  | [KTM Mini 68px] ID Card Mahasiswa              |
  |                 Ketuk untuk melihat & unduh    |
  |                 [ 👁 Lihat ]  [ ⬇ Unduh PNG ]   |
  +------------------------------------------------+

  [ GPA Trend Chart Card (IPS per Semester) ]
  [ Academic Menu List: Profil, KHS, KRS, Keuangan,
    UAPS/Tugas Akhir, Dokumen, Sertifikat, Izin ]
```

### 9.4 Profil Mahasiswa (`student_profile_screen.dart`)
- **Hero Biodata Card** (Royal Cobalt gradient): `68px` circular photo avatar (tap to refresh + `ThePamsMiniLoader` while loading), Name, copyable monospace `NIM`, Prodi, plus 3-column dark-glass tag bar (*Kelas | Shift | Status*).
- **3-Column Quick Metrics Row**: *IPK Berjalan* (Gold star), *Total SKS* (Cobalt cap), *Semester* (Emerald calendar).
- **Progres Masa Studi & Status Akun Card**:
  - `Progres Masa Studi` + degree pill (`S1`), subtitle `Semester 4 dari 14 • Sisa 10 semester`, `7px` rounded progress bar.
  - Hairline divider + status pills: **Berkas PMB: Berkas sudah sesuai** (green verified icon) & **Telegram: Koneksi telegram OK** (green send icon).
- **Categorized Biodata Cards** (`LiquidGlassSurface`): *Informasi Akademik*, *Data Pribadi* (with copy buttons on NIK/Email/HP), *Data Orang Tua / Wali*, *Pendidikan Asal*.

### 9.5 UAPS & Tugas Akhir (`thesis_screen.dart`)
- If active thesis exists: Royal Cobalt Header Card (Judul, Status, Abstrak) + *Dosen Pembimbing* card + *Riwayat Bimbingan* timeline tiles.
- If no active thesis: Compact friendly info banner (*"Belum Mengambil Tugas Akhir — Jelajahi topik penelitian dosen & calon pembimbing di bawah."*).
- **Always-Visible 3-Tab Exploration Module** (*Eksplorasi Tugas Akhir & Pembimbing*):
  - Horizontal `ChoiceChip` tabs: `Rekomendasi Penelitian (N)` | `Dosen Pembimbing (N)` | `Jalur & Perubahan`.
  - Live `TextField` search bar (`surfaceAlt`, `14px` radius, clear button).
  - Tab 0: Research scheme badge, bold title, `Ketua` / `Anggota` chips + *"Muat Halaman X dari Y"* pagination button.
  - Tab 1: Searchable lecturer directory (avatar + full title + NIDN).
  - Tab 2: Available thesis tracks (`SKRIPSI`, `KOMPREHENSIF`, `KARYA TULIS`) + advisor change permission badge & history.

### 9.6 Mentari Forum Diskusi (`mentari_native_forum_screen.dart`)
- Clean threaded post cards with author avatar (student's own posts render live `studentPhotoBytes`), timestamp, rendered HTML + inline zoomable image gallery, and optional Code-to-Screenshot attachments.
- **Sticky Bottom Bar**: Topic Switcher bar (`ForumTopicSwitcherBar` opening vertical `ForumTopicPickerSheet`) + Reply composer with **Bantu Jawab AI** (shows AI provider attribution pill) and **Kirim Kode sebagai Gambar**.

### 9.7 Mentari Pretest & Posttest (`mentari_native_quiz_screen.dart`)
- Top question progress bar + question number pills (`1..N`).
- Question card (`LiquidGlassSurface`) with cleanly selectable radio option tiles (`48dp+` height, cobalt active border).
- **AI Auto-Solve** floating trigger → shows `ThePamsAiThinkingOverlay` + final attribution badge (*"Dijawab oleh <Provider>"*).

---

## 10. Full 32-Screen Catalog

| Feature Area | Screens |
| :--- | :--- |
| **Navigation Shell (2)** | `MainNavigationScreen`, `PortalWebviewScreen` |
| **Home (2)** | `HomeDashboardScreen`, `InAppPortalBrowserScreen` |
| **Academic Portal (16)** | `AcademicHubScreen`, `StudentProfileScreen`, `AttendanceScreen`, `LectureScheduleScreen`, `KrsScreen`, `KhsScreen`, `AcademicGradesScreen`, `FinanceScreen`, `ExamCardScreen`, `SeminarCertificateScreen`, `AcademicDocumentsScreen`, `ThesisScreen`, `CourseProjectsScreen`, `AbsencePermitScreen`, `CampusInfoScreen`, `SatuUnpamHubScreen` |
| **Mentari E-Learning (7)** | `MentariHomeScreen`, `MentariCourseDetailScreen`, `MentariNativeForumScreen`, `MentariNativeQuizScreen`, `MentariNativeAssignmentScreen`, `MentariNativeQuestionnaireScreen`, `MentariQuizRecapScreen` |
| **Schedule (1)** | `ScheduleScreen` |
| **AI Assistant (2)** | `AiAssistantScreen`, `AiParaphraseScreen` |
| **Onboarding (2)** | `UserAgreementScreen`, `PermissionGateScreen` |

---

## 11. Copywriting, Localization & Accessibility Standards

- **Language**: Natural, polite Indonesian (`Kamu` / friendly academic tone). Never expose HTTP codes, stack traces, JSON keys, or internal terms like `WebView`, `Dio`, `JWT`, or `HAR` to end users.
- **Tap Targets**: Minimum `48 × 48dp` for every interactive button, icon button, chip, and list row.
- **Contrast**: Minimum WCAG AA (`>= 4.5:1` for normal text, `>= 3:1` for large text & UI borders) in both Light and Dark themes.
- **Font Scaling**: All cards and headers wrap or ellipsize gracefully under `1.3x–1.5x` Android system font scale without `RenderFlex overflow`.

---

## 12. Google Stitch Prompting Guide & Strict Guardrails

### 12.1 Recommended Prompt Pattern in Google Stitch
> *"Design a mobile screen for **The PAMs (UNPAM Mobile)** following `DESIGN.md`: use `Plus Jakarta Sans`, `CampusCurvedHeader` (`#355CEB` to `#2845C7`, `24px` bottom radius), cool alabaster canvas (`#F4F6FA`), crisp white `LiquidGlassSurface` cards (`18px` radius, `1px #E6ECF5` border, ultra-soft shadow), `PortalBottomNav` with floating circular Royal Cobalt active button, and Indonesian sentence-case UI copy."*

### 12.2 Strict Do's
- **DO** anchor every primary screen with `CampusCurvedHeader` (`24px` bottom radius, diagonal geometric lines).
- **DO** use `Plus Jakarta Sans` (`700/800` headings, `500/600` body) and `monospace` strictly for NIM/codes.
- **DO** apply `1px` borders (`#E6ECF5` light / `#22314E` dark) to every card and dialog.
- **DO** use `50×50` pastel squircles (`GlassAppIconBadge`) for icon menus.
- **DO** design explicit Loading, Empty, and Error states with friendly Indonesian copy.

### 12.3 Strict Don'ts (Hard Stops)
- **DON'T** use purple/violet hero gradients or neon/acid accents.
- **DON'T** use `Inter`, `Roboto`, `Arial`, or `Helvetica` as the primary font.
- **DON'T** use pure black (`#000000`) for dark mode canvas—always use `#0B1120` canvas + `#131D31` surface.
- **DON'T** use generic circular progress spinners or bottom SnackBars—use Lottie visuals and top floating toasts.
- **DON'T** use heavy black drop shadows, all-caps eyebrow template chrome (`A · B · C`), or unbordered floating text blocks.
