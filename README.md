# Ledgr

> **The most complete, feature-rich offline-first expense tracker app for Android.**

Built with Flutter and powered by 100% local SQLite storage, **Ledgr** combines every power-user capability of **Money Manager** with the crisp visual polish and fluid motion of **CRED** and **Slice**, the deep visual analytics of **Cashew**, and zero-cloud on-device intelligence (offline voice parsing, receipt OCR, and optional Gemini Nano local AI). No subscriptions, no ads, no accounts, and no mandatory cloud servers — **your financial data never leaves your device unless you choose to back it up to your own cloud folder.**

[![Version](https://img.shields.io/badge/version-v2.3.2%2B46-7C6FFF?style=flat-square)](https://github.com/balrajkumar09/ledgr/releases/tag/v2.3.2)
[![Platform](https://img.shields.io/badge/platform-Android%208.0%2B%20(API%2026%2B)-00E5A0?style=flat-square)](#build--test)
[![Offline](https://img.shields.io/badge/storage-100%25%20offline%20SQLite%20(v11)-38BDF8?style=flat-square)](#backup-restore--money-manager-compatibility)
[![Widgets](https://img.shields.io/badge/home%20widgets-13%20OLED%20widgets-F5C451?style=flat-square)](#android-integration-widgets-notifications--shortcuts)

---

## Screenshots

All screenshots below are rendered directly from the real Flutter app widgets using sample Indian demo data (`Obsidian Dark`, `OLED Black`, and `Alabaster Light`).

| Home (Daily & 30-Day Chart) | Calendar View | Insights (Cash-Flow Sankey) | Assets, Cards, Investments & Loans |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/01_home_daily.png" width="210" alt="Ledgr Home Daily View" /> | <img src="docs/screenshots/02_home_calendar.png" width="210" alt="Ledgr Calendar View" /> | <img src="docs/screenshots/04_insights_cashflow.png" width="210" alt="Ledgr Insights Cash-Flow Sankey" /> | <img src="docs/screenshots/05_assets_overview.png" width="210" alt="Ledgr Assets Overview" /> |

| Fast Single-Handed Entry | Receipt Detail Popup | Search & Filters | Settings & Themes |
| :---: | :---: | :---: | :---: |
| <img src="docs/screenshots/09_add_transaction.png" width="210" alt="Ledgr Add Transaction Keypad" /> | <img src="docs/screenshots/08_receipt_detail.png" width="210" alt="Ledgr Receipt Detail Popup" /> | <img src="docs/screenshots/06_search_filters.png" width="210" alt="Ledgr Search and Filters" /> | <img src="docs/screenshots/07_settings_more.png" width="210" alt="Ledgr Settings" /> |

| Pure OLED Black | Alabaster Light |
| :---: | :---: |
| <img src="docs/screenshots/10_home_oled_black.png" width="230" alt="Ledgr Pure OLED Black Theme" /> | <img src="docs/screenshots/11_home_alabaster_light.png" width="230" alt="Ledgr Alabaster Light Theme" /> |

---

## Why Ledgr Stands Out

- **Zero compromises on depth OR speed:** Built to track everything from a ₹20 chai to a home loan disbursement, credit card billing cycles, mutual fund SIPs, purchase EMIs with 18% GST splits, reward points, and multi-currency trips — all offline at 60/120 Hz.
- **Designed for Indian finances out of the box:** Indian Financial Year (FY) ranges, **78 built-in Indian bank/card/wallet/UPI brand logos**, **200 authentic category brand logos** (streaming, shopping, AI tools, food delivery, ride-hailing), `en-IN` offline voice recognition, UPI screenshot OCR, credit card Billed/Unbilled cycle logic, and **last / second-last working day salary cycles**.
- **Seamless Money Manager migration:** Full **Realbyte Money Manager `.sqlite` (`user_version=19`) and `.xlsx` import & export**, plus lossless Ledgr full backups and automatic Android SAF cloud backup to your own Google Drive, OneDrive, or Dropbox.

---

## Complete Feature Breakdown

### 1. Transactions & Multi-View Home
- **5 synchronized sub-views:** `Daily`, `Calendar`, `Monthly`, `Total`, and `Notes`.
- **Fluid month navigation:** Finger-following horizontal swipe across months in `Daily`, `Calendar`, `Monthly`, and `Stats` (weekly, monthly, and yearly), configurable in Settings between **Month Switch** and **Row Duplicate/Delete** swipe modes. Tapping the active bottom tab resets back to the current period and first sub-tab; pressing Android Back returns to the initial sub-tab before exiting.
- **Collapsible Overview & Last 30 Days Chart:**
  - Shows month **Income**, **Expense**, and **Balance** alongside a thin green/red daily bar chart (expanded by default, collapsible with one tap).
  - Independent **In / Out** checkboxes re-scale bars strictly to the selected series so large salary days never flatten small daily expenses.
  - Tap or scrub with thumb for exact date/value readouts with crisp haptics.
  - **Enlarge** button opens a full-screen horizontally scrollable historical chart with customizable window size.
- **Quick-Bookmark Template Strip:** Horizontal row right below the view switcher — tap any template to open the prefilled entry editor (never commits blindly).
- **Rich Day-Grouped Entries:**
  - Distinctly tinted day headers that always show **both** income and expense totals.
  - Notes appear **inline on their exact date** as compact one-line cards that expand on tap.
  - **Calendar view:** Green rewarding shading for **no-spend days** and small indicator dots **only when a standalone note exists** (separate from transaction memos).
  - **Monthly view:** Customizable, scrubbable paired bar graph — tapping a bar highlights the month; tapping the month in the list below opens it in `Daily`.
  - Transaction rows display category/brand badge, note, starred flag, recurring icon, attachment indicator, description preview, `#tag` chips (up to 4 + overflow count), optional foreign original amount, transfer fee, and running balance-after on single-account ledgers.
  - Clean color-coded amounts without redundant `+`/`-` signs — explicit minus (`-`) appears only for true negative entries (refunds/adjustments).
- **Batch Selection, Safe Delete & 30s Animated Undo:**
  - Long-press any transaction (Home, Accounts, or Cards) to enter multi-select batch delete with Select All / Cancel / Back support.
  - Every delete requires an explicit **confirmation prompt**.
  - After deletion (single or batch), a floating bottom **Undo bar** runs for **30 seconds** with an animated countdown clock icon; deleting again resets the timer for the latest delete.
- **Smart Home Alert Banners** (all individually toggleable in Settings → Home Banners, scrollable with the list):
  - **Budget Exceeded / Threshold Alerts** (consolidated, color-coded by amount & percentage)
  - **Minimum Balance Alerts** (consolidated summary across bank/wallet accounts below their configured minimum, showing current balance & shortfall)
  - **Urgent Credit Card Due Alerts** (`≤5 days` left or overdue, sorted most urgent first)
  - **Ongoing Purchase EMI Banner** (progress bar, months/amount remaining)
  - **Upcoming SIPs Banner** (consolidated expandable list of all remaining SIPs for the month)
  - **SIP Balance Shortfall Alerts** (flags accounts that won't cover remaining SIP debits this month)

---

### 2. Fast Single-Handed Entry & Receipt Popup
- **Receipt Detail Popup (`TxReceiptSheet`):** Tapping any transaction opens a receipt-styled modal with zero truncation, large auto-scaling (`FittedBox`) hero amount, full note & description, account/category/date/time/tags/foreign-currency/fee/balance-after metadata, attachment preview, and thumb-reachable **Delete | Copy | Edit** buttons. Tapping the amount jumps straight to editing.
- **Thumb-First Add/Edit Sheet (`AddTxSheet`):**
  - Top toolbar moved directly above the amount (`Bookmarks`, `Star`, `Save as Template`, `Close`).
  - **Inverted calculator keypad:** `1 2 3` on top row, `7 8 9` on third row, `00` left and `.` right, negative toggle (`−`), backspace (long-press clear), and collapsible `÷ × +` arithmetic operator panel that smoothly resizes the grid.
  - **`DONE`** advances focus to the next field; **`Save` / `Update`** sits cleanly above the keypad/keyboard and never hides behind Android's soft keyboard.
  - Tapping the open space beside the amount brings back the numeric keypad immediately; editing an existing entry starts in **overwrite/select-all** mode for instant replacement.
  - Toggle to add a **standalone date Note** directly from the `+` button.
- **Context-Aware Smart Pickers & Entry Helpers:**
  - **Two-column Account & Category pickers** (Type → Account, Main Category → Subcategory) occupying the bottom half of the screen, with an inline toggle to switch layout and reorder items synced with Settings.
  - Inline **Add Category / Subcategory** right inside the entry flow with a large keyword-searchable icon & **200-brand logo library**.
  - **Note autocomplete overlay** floating above inputs (top 5–7 matches + scrollable list, closes on outside tap, reopens on typing) with sentence-case keyboard capitalization.
  - Separate **Brief Note** and **Detailed Description** fields, plus inline **Add Tag** button.
  - **Date shortcuts:** `Today`, `Yesterday`, and full picker; explicit year always visible when viewing/editing older entries.
  - **Copy flow:** Prompts `Same Date`, `Today`, or **last 7 dates**, remembers your last choice highlighted, and opens prefilled UI instead of silently saving.
  - **Remembers last used** transaction type, account, and category.
  - **Collapsible Transfer Fee** row and support for **negative numbers** across Income, Expense, Transfer, and Fees.
  - **Custom Currencies & Reward Points:** Define currencies with custom exchange rates (e.g., `4 PTS = 1 INR`); convert automatically into primary currency net worth.
  - **Repeat / Specific Dates:** Full date selector up to **day 31** (automatically clamps `29/30/31` to the last valid day of shorter months such as February).
  - **Receipt Attachments:** Attach photos/PDFs and inspect them anytime in the built-in full-screen pinch-to-zoom viewer.

---

### 3. Offline Voice, Screenshot OCR & Local AI (Zero Cloud)
- **Speak to Add (Offline `en-IN` Speech-to-Text):**
  - Uses Android's native `SpeechRecognizer` defaulting to `en-IN` (with device-locale fallback) so Indian English accents, `"chai"`, `"auto"`, `"rupees"`, and bank names transcribe accurately.
  - Mic stays off by default until tapped; supports live pulsing feedback, auto-stop on silence, manual tap-to-stop, and editing the transcript before parsing.
  - **Deterministic zero-AI parser (`voiceTransactionParser`):**
    - Splits multi-transaction utterances (`"chai 20 and auto 50"`, `"bread and butter 50"` stays 1 entry!) and propagates shared payment accounts.
    - Converts spoken numbers (`"one fifty"` → `150`, `"2k"` / `"two thousand"` → `2000`, `"half k"` → `500`).
    - Detects Expense, Income, and Transfer directional patterns (`from HDFC to SBI`), relative dates (`today`, `yesterday`, `last night`, `day before yesterday`), generic payment synonyms (`gpay`, `phonepe`, `paytm`, `upi`, `cash`), and fuzzy-matches your accounts/cards without requiring prepositions (`"coffee 120 HDFC Bank"`).
    - Learns category & subcategory suggestions from your **historical transactions**.
- **Android Share-Sheet Screenshot OCR:**
  - Share any UPI/banking screenshot (PhonePe, Paytm, GPay, BHIM, bank apps) straight to **Ledgr**.
  - On-device OCR detects largest/currency-prefixed amounts (fixing common `₹` ↔ `7` misreads), masked last-4 account digits, bank names, and categories.
- **On-Device Gemini Nano Local AI Mode** (toggle in Settings):
  - Integrates `local-ai-gemini-nano-sdk` for multimodal text and screenshot parsing with full context (your accounts, categories, subcategories, and explicit 3-type JSON formats).
  - Supports **JSON array** output for multiple spoken transactions, required generated notes, human-readable suggested categories, and a collapsible **Prompt / Raw Response Inspector**.
  - Falls back cleanly to deterministic regex parsing when Local AI is off.
- **Review UI & Drafts Inbox (Bell Icon):**
  - Never auto-saves blindly — opens compact review cards with **solid pills** for detected fields and **dashed/amber pills** for missing fields, plus per-card `Edit`, `Save`, `Dismiss`, and `Save All`.
  - Unsaved voice/OCR/AI entries are cached locally in the **Drafts Inbox** (header bell icon with badge dot); drafts are intentionally excluded from backups.

---

### 4. Assets, Brand Logos & Account Ledgers
- **Organized Account Groups:** Collapsible sections for Cash, Bank Accounts, Credit Cards, Wallets & UPI, Savings, Investments, Loans & Dues, Other, plus **custom user-created account types**.
- **Drag-to-Reorder:** Rearrange accounts, cards, and entire sections with clean scroll separation plus explicit `Cancel` / Back-to-discard and `Save`.
- **Per-Account Controls:**
  - Soft-delete/disable accounts while preserving historical transactions.
  - Exclude from Net Worth (visually greyed out for instant identification).
  - Per-account default currency (great for reward point accounts).
  - Optional minimum balance threshold triggering Home shortfall alerts.
- **Rich Offline Logo Libraries:**
  - **78 offline Indian bank, card, wallet & UPI brand logos** (editable per account, searchable).
  - **200 authentic Simple Icons vector brand logos** for categories (Netflix, Amazon, Flipkart, Swiggy, Zomato, Uber, Rapido, ChatGPT, Claude, etc.) alongside a large searchable Material icon library.
- **Single-Account Detail Screen:**
  - Large modern hero card with faded background brand logo and thumb-reachable bottom-right `+` button.
  - Monthly swipeable ledger (tap month header to jump) grouped by date, showing **updated running balance after every transaction**.
  - **Balance Verification Ticks** (Banks & Wallets): verify balances inside an account with customizable validity period (default `6 days`); starting day `7`, a `"Verified Xd ago"` pill highlights accounts needing a check.
  - Scoped scrubbable expense bar chart with enlarged historical view.

---

### 5. Credit Cards (Cycle-Accurate)
- Compact **single-line card rows** showing card name, **Billed** column, and **Unbilled** column without truncating names.
- **Accurate billing cycle math:**
  - Expenses on the billing date stay in the same statement; the bill generates the **next day**.
  - Handles cross-month due dates cleanly (e.g., bill date `27th`, due date `7th` → next month's `7th`, never falsely overdue).
  - Backdated expenses added after bill generation automatically roll into **Billed**.
  - Pre-bill-date transactions stay strictly **Unbilled**.
  - **Overpaid credit balances** display properly as negative amounts in both list and detail views.
  - Shows **bill-paid date**, **days left to pay** pill, or **days until next bill generates**, with color-coded status separation.
- Set a **default payment bank account** per card (auto-selected on Pay Bill without altering history).
- Cycle-swipeable card detail view with billing cycle dates, month jump, Pay Bill action, and Purchase EMI button.

---

### 6. Loans & Purchase EMI Engine
- **Dedicated Loan Account Type:**
  - Tracks **Sanctioned**, **Disbursed**, and **Undisbursed** amounts separately (payments reduce balance without mutating disbursed principal; `% paid off` calculated accurately on `(disbursed − balance) / disbursed`).
  - **Inbuilt Actions:** `Log EMI` (records Principal transfer Bank → Loan **and** Interest transfer Loan → user-selected Interest account), `Add Disbursement`, `Prepayment`, `Rate Change` (for RBI repo rate updates), and `Sync Balance`.
  - Any direct transaction to/from the loan updates metrics automatically.
  - **Collapsible Loan Tracker card** with full **EMI Amortization Schedule popup** and interactive **Prepayment Simulator**.
- **Card & Account Purchase EMI Converter:**
  - Available right inside any card or account (no clutter on Home).
  - Configure amount, interest rate, tenure, processing fee, EMI amount, and start date with true **reducing-balance math** and **18% GST on both interest and processing fee**.
  - Automatically generates 2 upfront Month-1 entries (processing fee + GST) and 3 monthly expense entries (Principal, Interest, GST), all tagged `#emi`.
  - Ongoing EMI banner on both the account and Home screens with progress tracking, months left, and schedule view.

---

### 7. Investments & SIP Tracker
- **Dedicated Investment Account Type** (for mutual funds & stocks) with three quick actions:
  - **SIP:** Creates or links an existing **Repeat & Auto-Log** transfer rule with full custom schedule options, two-way synced for future entries (never alters history), tagged `#sip`.
  - **Lumpsum / Add More:** Records a transfer from your chosen bank account.
  - **Withdraw:** Records a transfer back to your chosen bank account.
- **Historical SIP Linking:** Attach past transactions to any SIP for accurate cumulative invested totals and installment counts.
- **Stop SIP:** Optionally deletes the recurring rule while keeping historical SIP stats in the account banner.
- Consolidated **Upcoming SIPs** banner and **insufficient-balance shortfall alerts** right on Home.

---

### 8. Analytics, Insights & Budgets
- **Analytics (`Stats`) Tab:**
  - Modes: `Expense`, `Income`, `Budgets`; periods: `Weekly`, `Monthly`, `Yearly` — all horizontally swipeable.
  - Interactive scrubbable Donut, Line, and Bar charts (identical depth for both Income and Expense).
  - Tap **Largest Expense / Income** to inspect the **Top 20 largest transactions** for that period.
  - **Category Drilldown:** Date-grouped, swipeable ledger aligned with your custom financial month cycle, **multi-select subcategory filter chips**, and scrubbable category bar chart.
  - **Nested Budgets:** Add category budgets and nested subcategory budgets enveloped neatly inside collapsible category cards.
- **Dedicated `Insights` Tab** (lazy-mounted for zero impact on other tabs):
  - **Pinned static header** with 5 sub-tabs: **`Cash Flow`**, **`Habits`**, **`Categories`**, **`Wealth`**, and **`Deep Dive`**.
  - **Customizable date range selector:** `30D`, `90D`, `6M`, `FY`, `1Y`, and `Custom`.
  - **Fixed vs Variable** category customization for accurate breakdowns.
  - **14 custom interactive visualizations:** Cash-Flow **Sankey** Diagram, Spending Pace vs linear budget ceiling, Savings Rate Trend, Fixed vs Variable Bars, Transfer Fees, Net Worth Area & **Waterfall**, Asset Allocation, Verification Freshness Bar, Weekday Spending Bars, Expense Histogram, Month-over-Month Slope Chart, Running Balance, and Credit Card Cycle Bill History.

---

### 9. Search, Combinable Filters, Tags & Category Migration
- **One-handed bottom-bar Search:** Tap `Search` twice to open keyboard immediately; Back returns to `Trans.` instead of exiting.
- **Combinable Optional Filters** (available on Search & Home): keyword, accounts/cards (two-column picker), categories/subcategories (two-column picker, filtered by selected type), amount range, starred-only, tags (multi-select), and period presets (`Weekly`, `Monthly`, `Yearly`, **last 3 Indian Financial Years**, `Custom Range`).
- **Full Tags Manager** (`Settings → Tracking & Tools → Tags`): create, rename, merge, delete, inspect entry counts/totals, and jump straight to filtered transactions.
- **Category Migration Tool:** Bulk-move transactions from any category/subcategory to another with customizable filters and optional bulk `#tag` assignment.

---

### 10. Android Integration: Widgets, Notifications & Shortcuts
- **13 OLED-Ready Home Screen Widgets** (with scrollable `RemoteViewsService` lists and global **Privacy Mode** masking — **full numbers**, never shortened to `3.4k`):
  1. Balance Widget
  2. Compact Summary Widget
  3. Quick Add Widget
  4. **Quick-Tap Logging Widget** (one-tap logging without opening the app)
  5. **Quick Parse Box Widget** (type `"chai 40 hdfc bank"` right on the home screen → parses into Drafts Bell!)
  6. **Credit Cards Widget** (scrollable, color-differentiated *All paid* vs *Due in Xd* pills)
  7. **Accounts Widget** (scrollable account balances)
  8. **Categories Widget** (scrollable category breakdown)
  9. **Budgets Widget** (scrollable budget progress)
  10. Chart Widget
  11. Net Worth Sparkline Widget
  12. Budget Pace Widget
  13. No-Spend Streak Widget
- **Persistent Quick-Parse Notification:** Optional always-on notification with inline `RemoteInput` text box to capture transactions directly from the shade (adaptive Light & Dark colors).
- **Daily Reminder Notification:** Configurable time with quick action buttons (`Log Now`, `Already Logged`).
- **4 Draggable App Shortcuts** (long-press launcher icon): `Add Expense`, `Add Income`, `Transfer`, and `Stats`.

---

### 11. Security, Themes, Preferences & Liquid Glass UI
- **Biometric Lock:** Supports **Fingerprint** and **Samsung One UI Face Unlock** with smart session handling (stays unlocked across quick app switches until screen locks or app closes) and fixed fallback unlock.
- **Privacy Mode:** Masks all figures across Home, summary/minimized charts, Search, Receipt popup, pickers, and every home-screen widget; **unhiding requires biometric auth** when enabled.
- **Themes:** `Obsidian Dark`, pure **`OLED Black`** (pitch-black `#000000` for AMOLED displays), `Alabaster Light`, `Porcelain Light`, and `System` (with independent **Default Dark** and **Default Light** preferences).
- **Optional iOS 27 Liquid Glass UI:** Toggleable frosted refraction, sliding pill dock with drag-to-scrub, and glass switches/controls.
- **Custom Financial Month Start Date:** Fixed day of month **or automatic `Last Working Day` / `Second Last Working Day`** (skipping weekends). Cycles starting after the 15th automatically label under the **next month** consistently across Home, Stats, and Category Drilldowns.
- **Collapsible Settings (`More`):** All sections start collapsed by default and cleanly organized by parent group.
- **Reorder Settings:** Drag-to-reorder Quick Templates, Expense/Income Categories, and Subcategories (synced directly with the entry pickers).

---

### 12. Backup, Restore & Money Manager Compatibility
- **Automatic Cloud Backup via Android Storage Access Framework (SAF):**
  - Works with **Google Drive, OneDrive, Dropbox**, or any SAF document provider — no OAuth backend or API keys required.
  - Pick your folder once (`takePersistableUriPermission`).
  - **WorkManager** periodic backups with customizable interval (**default `1 day`**), network constraints, retries, mutex concurrency guard, and **latest 5 backup retention** (never deletes unrelated files).
  - Optional **AES-256 encryption** and strict metadata + DB schema validation (`v11`) before overwriting anything.
- **Realbyte Money Manager Interoperability:**
  - Import & Export **`.sqlite` (`user_version=19`)** (preserves starting balances, account groups, and full structure; never wipes Ledgr-only features on import).
  - Import & Export **`.xlsx` Excel** matching the exact Money Manager template.
- **Lossless Full Ledgr Backup:**
  - Export/Restore complete database + settings via `.db` or multi-sheet `.xlsx` (including Loans, Purchase EMIs, Investments/SIPs, custom currencies, verification dates, sort orders, tags, and preferences).
  - Optional **media attachment `.zip` bundle** (excluded by default to keep backups lightweight).

---

## Tech Stack & Architecture

| Layer | Technology |
| :--- | :--- |
| Framework | Flutter (`material_ui`) + Dart (`sdk: ^3.14.0`) |
| Local Database | SQLite (`sqflite`, schema `v11`) — 100% offline |
| State Management | `ChangeNotifier` (`AppController`) with memoized computed caches |
| Native Android Bridge | Kotlin (`MethodChannel` for Biometrics, `SpeechRecognizer`, Receipt OCR, `local-ai-gemini-nano-sdk`, SAF Cloud Backup, WorkManager, Quick-Parse Notification, 13 AppWidgets & 4 Shortcuts) |
| Glass & Motion | `liquid_glass_widgets`, custom `RepaintBoundary`-isolated charts & springs |
| Backup Formats | SAF encrypted `.zip`, SQLite `.db`, Realbyte MM `.sqlite` (`v19`), `.xlsx` |

```text
ledgr/
├── lib/
│   ├── main.dart                     # App bootstrap, theme & biometric gate
│   ├── models/                       # Accounts, Txns, Loans, EMIs, SIPs, Drafts, Currencies
│   ├── state/app_controller.dart     # Core state, alerts, analytics, backup/restore bridges
│   ├── theme/ledgr_theme.dart        # Obsidian, OLED, Alabaster & Porcelain palettes
│   ├── services/                     # SQLite, Excel/MM sync, Voice/OCR/AI parsers, Engines
│   ├── screens/                      # 22 screens & modal sheets
│   └── widgets/                      # Charts, Sankey, Receipt, Keypad, Logos, Glass, Motion
├── android/app/src/main/kotlin/app/ledgr/ledgr/
│   ├── backup/                       # SAF BackupManager, Worker, Restore, Crypto, Metadata
│   ├── LedgrWidgets.kt               # 11 OLED home widgets + RemoteViewsService lists
│   ├── QuickInputWidget.kt           # Home-screen Quick Parse Box widget
│   ├── QuickLogWidget.kt             # One-tap Quick Log widget
│   ├── QuickParseNotification.kt     # Persistent inline RemoteInput notification
│   ├── DailyReminder.kt              # Daily reminder notifications & boot receiver
│   ├── ReceiptOcrHelper.kt           # On-device receipt/UPI screenshot OCR
│   └── LocalAiBridge.kt              # Gemini Nano Local AI SDK bridge
└── test/                             # Unit & widget test suites (156 passing tests)
```

---

## Branches & Releases

- **`main` (stable — `v2.3.2+46`, tagged [`v2.3.2`](https://github.com/balrajkumar09/ledgr/releases/tag/v2.3.2)):** Production-ready stable release documented here. Also tagged [`v2.3.1`](https://github.com/balrajkumar09/ledgr/releases/tag/v2.3.1) (code identical prior to the `versionCode 46` bump).
- **`feat/design-system-themes` (experimental):** In-progress alternate design systems (*Atelier* glass bento & *Mono* editorial cover morph) kept isolated from `main` while stabilizing slow-swipe interactions.

---

## Build & Test

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

> Sample-file integration tests (`excel_import_test.dart`, `v150_features_test.dart`, `v180_sqlite_test.dart`) automatically skip unless `LEDGR_MM_SAMPLE_XLSX` / `LEDGR_MM_SAMPLE_SQLITE` environment variables are provided.

---

## Privacy

Ledgr is built **offline-first with zero telemetry, zero analytics SDKs, zero ads, and zero cloud accounts**. Speech recognition, receipt OCR, optional Gemini Nano AI parsing, SQLite storage, and SAF cloud backups all run strictly on-device under your own control.
