# ScholarBird Design System Guide (`scholarbird_design_system`)

**Package:** `packages/design_system`  
**Brand Identity:** ScholarBird — *Fly Towards Your Future* (Academic Blue & White Material 3)

---

## 1. Color Tokens ([scholarbird_colors.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/design_system/lib/colors/scholarbird_colors.dart))

| Token | Hex | Role | WCAG AA Contrast Check |
| --- | --- | --- | --- |
| `ScholarBirdColors.primary` / `AppColors.primary` | `#1D4ED8` | Primary brand actions, active indicators | `>= 4.5:1` with `#FFFFFF` |
| `ScholarBirdColors.primaryDark` / `AppColors.primaryDark` | `#1E3A8A` | Hero headers, active nav text, focus emphasis | `>= 7.0:1` with `#FFFFFF` |
| `ScholarBirdColors.primarySoft` / `AppColors.primarySoft` | `#EFF6FF` | Active nav backgrounds, info pills | High contrast with `#1E3A8A` |
| `ScholarBirdColors.background` | `#F8FAFC` | Application scaffold canvas | `>= 10.0:1` with `ink` |
| `ScholarBirdColors.surface` | `#FFFFFF` | Cards, sidebars, dialogs, data tables | Clean hairline border `#E2E8F0` |
| `ScholarBirdColors.surfaceSubtle` | `#F1F5F9` | Table headers, neutral badges, resize tracks | — |
| `ScholarBirdColors.ink` | `#0F172A` | Primary headings & data cells | `17.7:1` on white |
| `ScholarBirdColors.body` | `#475569` | Body paragraphs & subtitles | `>= 4.5:1` on white |
| `ScholarBirdColors.muted` | `#64748B` | Captions, metadata, hints | `>= 4.5:1` on white |
| `AppColors.success` / `successSoft` | `#047857` / `#ECFDF5` | Verified, accepted, Pro active states | `>= 4.5:1` |
| `AppColors.warning` / `warningSoft` | `#B45309` / `#FFFBEB` | Pending review, deadlines, cautions | — |
| `AppColors.danger` / `dangerSoft` | `#B91C1C` / `#FEF2F2` | Errors, rejected, suspended alerts | `>= 4.5:1` |

**Design Restraint:** No neon accents, glassmorphism, drop-heavy 3D effects, or multi-stop flashy gradients.

---

## 2. Typography ([scholarbird_typography.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/design_system/lib/typography/scholarbird_typography.dart))

- **Font Stack:** `fontFamily: 'Roboto'` with `fontFamilyFallback: ['Manrope', 'Roboto', 'Segoe UI', 'sans-serif']` (no external Google Fonts runtime network dependency; Manrope `.ttf` is used by the `printing` PDF generator and falls back gracefully in UI when local `.ttf` files are absent from `assets/fonts/`).
- **Scale:**
  - `AppText.display`: `26px`, Bold (`w800`), line-height `1.2`
  - `AppText.headline`: `20px`, Semi/Bold (`w700`), line-height `1.25`
  - `AppText.title`: `17px`, Bold (`w700`), line-height `1.3`
  - `AppText.subtitle`: `14px`, Medium (`w500`), `#475569`, line-height `1.45`
  - `AppText.body`: `14px`, Regular (`w400`), `#475569`, line-height `1.5`
  - `AppText.metric`: `28px`, `w800`, `FontFeature.tabularFigures()` for KPI alignment & tables
  - `AppText.caption`: `12px`, `w500`, `#64748B`

---

## 3. Spacing, Radius & Elevation ([scholarbird_spacing.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/design_system/lib/spacing/scholarbird_spacing.dart))

- **Spacing Scale:** `xxs: 4`, `xs: 8`, `sm: 12`, `md: 16`, `lg: 20`, `xl: 24`, `xxl: 32`.
- **Borders & Shapes:** Hairline `1px` `#E2E8F0` borders over heavy drop shadows; `12px` radius on buttons/inputs, `14px` on cards, `16px` on dialogs, `999px` pill badges.

---

## 4. Shared Components ([scholarbird_widgets.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/packages/design_system/lib/widgets/scholarbird_widgets.dart))

1. **`ScholarBirdAdaptiveShell`**: Responsive scaffold rendering collapsible sidebar + top header (`>= 840px`) or drawer + app bar (`< 840px`), supporting shortcut hints and ARIA/Semantics landmarks.
2. **`SectionHeader`**: Semantic `header: true` section title + optional subtitle and trailing action.
3. **`ScholarBirdStatCard`**: Tabular KPI tile with soft semantic icon container.
4. **`ScholarBirdStatusBadge`**: WCAG AA pill badge (`ScholarBirdTone.info | success | warning | danger | neutral`).
5. **`ScholarBirdStateView`**: Standardized `loading`, `empty`, and `error` panels with `Semantics(liveRegion: true)` and optional retry/clear CTA.
6. **`ScholarBirdBarChart`**: Clean horizontal bar distribution chart with accessible semantics and tabular numeric labels.
7. **`ScholarBirdDataTableCard`**: Framed scrollable DataTable surface for Web & Desktop operations tables.
8. **`ScholarBirdMasterDetail`**: Draggable split-pane inspector (`MouseRegion` column resize handle, clamped `28%–55%` detail pane width).

---

## 5. Accessibility Checklist Verified
- **Contrast:** Verified via unit tests in [design_system_and_ui_test.dart](file:///d:/ScholarBird-Scholarship-Finder-App-main/ScholarBird-Scholarship-Finder-App-main/test/design_system/design_system_and_ui_test.dart) (`>= 4.5:1` on primary, ink, body, muted, success, danger).
- **Font Scaling:** Tested at `1.4x` text scale with dynamic grid card sizing (`* textScale`) to prevent overflow.
- **Touch & Click Targets:** Enforced `minimumSize: Size(0, 48)` on Elevated/Outlined buttons and `Size(44, 44)` on IconButtons.
- **Keyboard & Focus:** Desktop `FocusTraversalGroup`, visible `#2563EB` focus highlights, `TextInputAction.next/done`, and `Ctrl+1..7`, `Ctrl+B`, `Ctrl+F` shortcuts.
- **Screen Readers:** `Semantics(header: true)`, `Semantics(liveRegion: true)` on async states, descriptive card labels, and tooltips across all icon actions.
