# Ledgr

An offline-first Flutter Android expense manager built with modern animations and OLED-ready design, offering full Money Manager SQLite & Excel compatibility.

## Features

- **Transactions & Views:** Daily, Calendar (with green no-spend shading & note dots), Monthly (customizable scrubbable bar chart), Total, and Notes views with finger-following swipe navigation.
- **Fast Single-Handed Entry:** Thumb-reachable actions, expandable arithmetic keypad with negatives (`-`), `00`, date shortcuts (`Today` / `Yesterday`), note autocomplete, two-column Account/Category pickers, custom currencies/reward points, multi-tag support, and receipt attachments with full-screen pinch-to-zoom viewer.
- **Assets & Credit Cards:** Collapsible account groups, drag-to-reorder, custom account types, soft-disable, excluded-from-net-worth styling, 70+ Indian bank/wallet/fund logos, per-account default currency, Bank/Wallet balance verification ticks, and credit card Billed/Unbilled split with next-day bill generation & due countdowns (including overpaid credit balances).
- **Analytics & Budgets:** Interactive scrubbable charts, category drilldown with multi-select subcategory filters, Top 20 largest transactions modal, category & subcategory budgets with collapsible alerts, and search + combinable filters (incl. last 3 Indian Financial Years, starred, and tags).
- **Tags Management:** Full CRUD tag manager (`More → Power Tools → Tags`) with rename, merge, delete, entry stats, and multi-select filtering across Home and Search.
- **Backup & Restore:**
  - Realbyte Money Manager `.sqlite` (`user_version=19`) and `.xlsx` import & export
  - Lossless Full Ledgr Backup (`.db` & multi-sheet `.xlsx`) with optional media attachments `.zip` bundling (excluded by default)
- **Android Integration:**
  - 8 OLED home screen widgets (scrollable `RemoteViewsService` lists for Credit Cards, Accounts, Categories & Budgets) with global Privacy Mode
  - Long-press draggable app shortcuts (Add Expense, Add Income, Transfer, Stats)
  - Biometric lock (Fingerprint & Samsung One UI Face Unlock)
- **Themes:** Obsidian Dark, pure OLED Black, Light, and System.

## Build & Test

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

> Sample-file integration tests (`excel_import_test.dart`, `v150_features_test.dart`, `v180_sqlite_test.dart`) automatically skip unless `LEDGR_MM_SAMPLE_XLSX` / `LEDGR_MM_SAMPLE_SQLITE` are set.
