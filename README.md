# S.A Traders billing system

S.A Traders manages scaffolding and construction-material rentals for one shop. The current Android app is **native Flutter/Dart**, using Firebase Authentication, Cloud Firestore and Riverpod. This repository also retains the older browser/JavaScript app, a separate legacy Android wrapper and an optional Node WhatsApp reminder service. New mobile features belong in `lib/` and `android/`, not the legacy `android-app/`.

This README is the project handoff and a platform-neutral behavior specification. Read the source and tests for final details, especially before changing monetary calculations or historical Firestore records. **Update this README in the same change as every feature, field, calculation, screen or release-process change**; see `AGENTS.md`.

## Shipped features and screens

| Area | Current behavior | Source |
| --- | --- | --- |
| Home | Collection Centre, oldest unpaid cycle, projected seven-day renewals, physical pieces out, outstanding and recent bills | `lib/features/home/` |
| Bills | Search and status filters; create rental, custom shop or Column Box bill | `lib/features/billing/presentation/bills_screen.dart`, `home_shell.dart` |
| Rental form | Editable bill number, customer/site, start date, cycle length, material quantities/rates, wood sizes/per-foot rates, transport/handling, refundable advance, review before save | `lib/features/billing/presentation/bill_form_screen.dart` |
| Bill details | Fixed Summary, Cycles, Materials and Payments tabs with a persistent Invoice shortcut. Total due/paid/pending with oldest unpaid cycle, pending periods with dates and remaining amounts, per-cycle Paid/Partly paid/Pending status and preselected payment/invoice actions, customer-wide open-bill summary, material activity timeline, quick actions and password-protected edit/close/delete menu | `lib/features/billing/presentation/bill_detail_screen.dart`, `domain/bill_detail_view.dart` |
| Customer materials | Bill Details opens a separate white material statement: each open bill has six current non-wood balances and its active single-cycle rent; the final row totals quantities and one-cycle rents. Share the full-width paper as a photo. | `lib/features/inventory/domain/material_holdings.dart`, `presentation/customer_material_statement_screen.dart` |
| Inventory | One row for every open rental bill across customers, with customer, bill no, date, site, six non-wood quantities and total; separate stock editors, including wood | `lib/features/inventory/` |
| Rental invoice | Choose any accrued cycle or preview the next cycle; share PDF/image; customer/shop details, terms, item/qty/rate/amount, due/paid/pending | `lib/features/invoice/presentation/invoice_screen.dart` |
| Column Box | Separate list, create/edit, centring and manually sized boxes, per-size shutters and optional staging, day-based totals, invoice/PDF/print, mark paid, delete with five-second Undo | `lib/features/column_box/` |
| Other records | Custom one-time shop bills and payments, delivery/return slips and challans, reports and payment CSV sharing | `lib/features/custom_bills/`, `slips/`, `reports/` |
| Alerts | Overdue, due today, upcoming seven days, detected-payment suggestions and reminder history; links to exact bills | `lib/features/notifications/` |
| More/Admin | Daily-reminder and payment-detection controls, appearance, inventory, invoice terms, file backup/restore, account and admin-only reset | `lib/features/home/presentation/home_shell.dart`, `admin/` |

Phone navigation: **Home / Bills / Create / Customers / More**. Reports, Cash book, Notifications, Slips and Admin open from More. Wider layouts use a navigation rail. Appearance supports system, light and dark themes.

## Repository map

| Path | Responsibility |
| --- | --- |
| `lib/main.dart`, `lib/app.dart` | Firebase/theme/reminder startup and auth-gated app |
| `lib/core/constants.dart` | Shop identity, material/wood catalogs and collection keys |
| `lib/core/providers.dart` | Riverpod repositories, auth/Firestore streams and hydrated rental bills |
| `lib/core/theme/`, `lib/core/widgets/` | Material 3 tokens, glass components and reusable controls |
| `lib/features/<feature>/{data,domain,presentation}/` | Persistence, pure calculations/models and screens, where applicable |
| `android/` | Current Flutter Android runner and Firebase/signing configuration |
| `test/` | Flutter domain and widget tests, including legacy calculation parity fixtures |
| `docs/flutter-design-system.md` | Detailed visual tokens and UI behavior |
| `.github/workflows/flutter-native.yml` | Flutter analysis, tests and signed APK artifact |
| `firestore.rules` | Current Firestore access rule; deploy separately |
| Root `index.html`, `app.js`, `*-2026.js`, `firebase-db.js`, `tests/` | Older web implementation/tests; parity reference, not Flutter runtime |
| `android-app/` | Older Java/WebView Android implementation; not the native Flutter app |
| `whatsapp-reminders/` | Optional external Node reminder service with its own README/tests |

## Setup, authentication and release

1. Install Flutter **3.47.0**, its bundled Dart SDK, Android SDK and JDK 17. Run `flutter pub get` at the repository root.
2. Keep the Android application ID `com.satraders.billing`. `android/app/google-services.json` identifies the existing Firebase Android app. Configure Firebase for your own deployment; never commit Auth passwords or release signing material.
3. Enable **Email/Password** in Firebase Authentication and provision the shop account. The old local `admin / shiva` lock is not the Flutter login. Set a trusted Firebase Auth custom claim `admin: true` for admin-only UI actions if needed.
4. Before deploying firestore.rules, assign admin=true to the owner and staff=true only to trusted billing staff in Firebase Authentication, refresh sessions, and test permissions. Unclaimed accounts will be denied. Staff can read shop records and write sales, expenses, sequences and receipts. Admin controls deletes, stock, terms and restore. APK builds do not deploy rules or set claims.
5. Run `dart format lib test`, `flutter analyze --no-fatal-infos --no-fatal-warnings`, `flutter test` and `flutter run` for a development device.
6. Push to `flutter-native-port` or dispatch **Flutter native billing app** in GitHub Actions. CI pins Flutter 3.47.0 and Temurin JDK 17 (the runner default Java can be too new for Gradle 8.14.3), formats/analyzes/tests, builds a signed APK, verifies its signature and uploads `sa-traders-flutter-release-apk`. Set GitHub secrets `KEYSTORE_BASE64`, `KEYSTORE_PASSWORD`, `KEY_ALIAS`, `KEY_PASSWORD` for the **existing signing key**. Extract and install `app-release.apk`, not the artifact ZIP. A `[preview]` commit skips signing/APK.

The current Flutter release targets Android. The old wrapper has other workflows; do not confuse their artifacts. `pubspec.yaml` and `android/app/build.gradle` have separate version metadata; inspect both for releases.

## Firestore layout and schema

Every collection lives at `sa_traders/business/<collection>/<document>` (`sa_traders` collection, `business` document, then a subcollection). `BillingRepository` looks first for legacy Base64 URL-safe, unpadded IDs derived from natural keys, then plain IDs from an early Flutter build. Updates preserve the found ID. Old records require no migration. Hydrated cycles, totals and balances are derived in memory, not written back to old bills.

| Collection | Natural key | Main stored fields |
| --- | --- | --- |
| `bills` | `bill_no` | `name`, `mobile`, `place`, `start_date` (`yyyy-MM-dd`), `cycle_days`, `status` (`open`/`closed`), quantity/rate and wood/rate fields below, transport fields, `advance_amount`, `payments[]`, `return_history[]`, `additional_history[]`, creation/closure timestamps and actors; optional `payment_audit[]`, `history_audit[]`, `bill_audit[]` |
| `customers` | `mobile` | `customer_id`, `name`, `place`, `created_at` |
| `customBills` | `bill_no` | Customer/site, material/wood/rates, transport fields, `status`, `dashboard_visible`, `payments[]`, return/addition history, timestamps; separate one-time calculation |
| `column_box_bills` | `id` | `invoiceNo` (`CB-0001` sequence), `createdAt`, `customerName`, `phone`, `place`, `days`, `transport`, `labourUp`, `labourDown`, `advancePaid`, optional `amountPaid` (old records default to 0), `items[]`, `itemsTotal`, `grandTotal`, `balanceDue`, `status` (`unpaid`/`paid`) |
| `slips` | `slip_no` | `type` (`DELIVERY`/`RETURN`), `date`, customer/contact/site, trip/vehicle/driver/note, `items`, `wood`, creation metadata |
| `challans` | `challan_no` | `type` (`DELIVERY`), `date`, `note`, `items`, `wood`, creation metadata |
| `inventory` | `item` | Material `stock_qty` or wood `stock_map`; holdings are computed from bills |
| `settings` | `key` | `value`; includes `terms_invoice` and sequences such as `column_box_invoice_seq`, `customer_seq` and slip/challan counters |

### Material catalog

| Key | Label | Quantity field | Rate field | Default per-cycle rent |
| --- | --- | --- | --- | ---: |
| `jackey` | Jackey | `jackey_qty` | `jackey_rate` | ₹65 |
| `jackey9` | 9 Jackey | `jackey9_qty` | `jackey9_rate` | ₹100 |
| `sheet` | Sheet | `sheet_qty` | `sheet_rate` | ₹35 |
| `half_sheet` | Half Sheet | `half_sheet_qty` | `half_sheet_rate` | ₹30 |
| `span` | Span | `span_qty` | `span_rate` | ₹100 |
| `inner3m` | 3M Inner | `inner3m_qty` | `inner3m_rate` | ₹60 |

Wood size strings are stored in `wood_12`, `wood_9`, `wood_6`, `runner`; their rate fields are `wood_12_rate` (₹18/ft), `wood_9_rate` (₹18/ft), `wood_6_rate` (₹15/ft), `runner_rate` (₹7/ft). Example `8×5+10×2` means five eight-foot pieces plus two ten-foot pieces. In history, wood is a nested `wood key → size in feet → piece count` map. First-cycle charges use `transport_up_trips`, `transport_up_charge`, `transport_down_trips`, `transport_down_charge`, `loading_charge`, `unloading_charge`.

### Nested records

- Rental payment: `payment_id`, `amount`, `payment_date`, `method`, `note`, `cycle_index`, `cycle_start_date`, `cycle_end_date`, `created_by`, `created_at`. Legacy payments can lack IDs/cycles; correction matches original position/content, and invoice display allocates uncategorized credits oldest-first without changing Firestore.
- Return: `rid`, shared `return_group_id` when one physical return spans bills, `date`, `note`, `effective_from_cycle`, `items` (six keyed counts), `wood` (wood key → size → count), creation actor/time. Additions have analogous `aid`, date, note, effective cycle and item/wood maps. Corrections retain audit rows where implemented.
- Optional Column Box item `extras` stores shutters (piece count), rate per piece, daily (bool), staging height in feet, charge per size and stagingDaily (bool) as keys `shutters, rate, daily, height, charge, stagingDaily`. Missing extras cost zero. Create/edit defaults each fee to one-time. Per day multiplies by rental days only. Screen, print and PDF split charges into rows without unit rates. Use this release or newer when editing bills with extras to avoid losing them.
- Column Box item: `type` (`centring`/`column_box`), `width` and `depth` in inches, `height` in feet, `qty`, `ratePerDay`, `amount`. Centring has no meaningful size. Rates are stored and visible on create/edit only, never on invoice/PDF.

Backup/restore selects a **`.json` file** with `schema: sa-traders-firestore-v1`, `exported_at`, `business`, `data` for the ten supported collections. It validates record keys and preserves Firestore timestamps, dates and geopoints. Restore **replaces existing records in each included collection**, after a count-and-confirm dialog; admin restore first requires a saved recovery file, then writes one atomic batch of at most 500 operations. Pause concurrent work while restoring. Maximum import size: 100 MiB. Export a current backup first.

## Billing rules: portable implementation contract

The authoritative code is `lib/features/billing/domain/billing_calculator.dart`; parity fixtures are in `test/billing_calculator_test.dart`. Do not change money or date semantics during a UI redesign.

1. **Rounding and rent:** `moneyRound(x)` rounds to two decimal places with the Dart implementation. A material line is `round2(qty × rate per cycle)`; material total is `round2(sum of lines)`. A wood category is `round2(sum(size feet × pieces) × per-foot rate)`; wood total is `round2(sum of categories)`. Cycle rent is `round2(material total + wood total)`.
2. **Transport and deposit:** `round2(up trips × up rate + down trips × down rate + loading + unloading)` is charged in **cycle 1 only**. Refundable `advance_amount` is shown separately, not included in rent or applied to the payment balance.
3. **Dates/cycles:** Normalize at UTC midnight and store `yyyy-MM-dd`. Cycle 1 starts at `start_date`; a `D`-day cycle ends at start + `D−1` days; the next begins the following day. Event on/before start → cycle 1; otherwise `floor(days_between(start,event)/D)+1`. Cycle length clamps to 1–3650. Closed bills stop at `closed_at`; open bills accrue through today's UTC date, capped at 499 generated cycles.
4. **Material timeline:** For cycle `n`, start with original quantities/wood; apply additions and returns with `effective_from_cycle <= n`. Snapshots clamp quantities to zero and omit nonpositive wood sizes. A return dated after a new cycle begins can deliberately apply from **any valid cycle 1 through current cycle + 1** and recalculate prior rent. Additions normally apply in the cycle after their date. Ledger validation rejects corrections that make a later balance negative.
5. **Totals/payments:** `total_due = round2(sum(generated cycle totals))`; `total_paid = round2(sum(payment amounts))`; `pending = round2(max(0,total_due−total_paid))`. Payment selects a cycle, checks its remaining amount and current bill balance, and reloads the bill before save. Duplicate amount/date asks for confirmation.
   Bill Details derives a read-only cycle allocation: apply explicitly tagged payments to their matching cycle, then apply untagged legacy payments oldest-first to remaining cycle charges. Each cycle displays Paid, Partly paid or Pending from its allocated amount. Unmatched/overpaid credits are flagged for review instead of being assigned to a false cycle. The main due/paid/pending values still come unchanged from `hydrateRentalBill`; this view never rewrites old payments. Opening payment from a cycle preselects it in the entry sheet. The sheet and save recheck cap a new/edit payment to both the bill's pending amount and the selected cycle's remaining amount, including legacy credits; record an excess against another cycle separately.
6. **Cross-bill return:** Match another open bill by normalized last-ten-digit phone. If both phones are absent, require normalized name **and** site. Allocate to selected bill first, then other matching open bills; never exceed available material/wood-size balance. Reject the entire entry if any piece cannot be allocated. Preview bill split/effective cycles; re-read and update all affected bills atomically via Firestore transaction. Grouped edit/delete touches all affected bills.
7. **Spreadsheet holdings:** Use each open bill's **current** hydrated `balance_qty` (original + additions − returns), not an invoice-cycle snapshot. Inventory shows one row per open rental bill across customers. Bill Details has a button to a separate statement filtered to the same customer. Sum all six non-wood quantity columns in the final row; intentionally omit wood from the quantity tables. The statement also shows each bill's active cycle `rent` (material plus wood if present, after effective additions/returns) and the sum of these per-bill one-cycle rents. Exclude cycle-1 transport/loading/unloading, refundable deposit, payments, outstanding and prior cycles. A bill with no started cycle has ₹0 cycle rent. The photo share captures the whole statement paper at its full width, independent of the horizontally scrolled phone preview.
8. **Custom shop bill** — Material and wood rent plus an advance equal to that rent, transport, loading and unloading. Keep the original rounding order and total for every bill. The advance is part of the charge and does not count as a payment. Invoice opens a white preview with PNG sharing.
9. **Column Box:** Each line sums separately rounded box rent (`qty × ratePerDay × days`), shutters (`shutters × rate × applicable days`) and staging (`charge × applicable days`). One-time uses one day; `itemsTotal = round2(sum(lines))`; `grandTotal = round2(itemsTotal + transport + labourUp + labourDown)`; `balanceDue = round2(max(0,grandTotal−advancePaid−amountPaid))`; `status = paid` iff balance is zero. Require days ≥ 1, no negative amounts, customer name, at least one item with qty > 0 and positive width/depth/height for a nonzero box. Indian currency grouping (e.g. ₹1,25,000). Allocate `CB-0001` via a transaction on the settings sequence.

### Implementing the same feature in another app or website

Reuse the stored field names and behavior, not Flutter widgets:

```text
load sa_traders/business/bills
for each bill, hydrate through the requested date:
  for each cycle, snapshot original + effective additions − effective returns
  rent = rounded material lines + rounded wood categories
  add transport to cycle 1 only
  due = sum(cycle totals); paid = sum(payments); pending = max(0, due − paid)
for customer holdings, match open bills by phone or name + place fallback
show each open bill's current six non-wood balances and active cycle rent in one row; sum columns and per-bill cycle rents
for a cross-bill return, preview split, validate every ledger, commit atomically
```

Port the exact rounding points, event ordering, cycle boundaries and field defaults. Use `test/` fixture values to compare a second frontend field-for-field against Dart. The older web code supplies additional historical cases but is not the current runtime.

## Notifications, payment detection, WhatsApp

- `ReminderService.refreshFromCloud()` hydrates open rental/custom bills and caches an on-device reminder snapshot with future cycles. `reminderCategories()` yields pending, due today and next-seven-days entries when charges are uncovered. Overdue means pending with a date before today.
- Optional Workmanager/local notifications use that **last cached snapshot**, group by phone/customer, suppress duplicates once per calendar day and keep up to 2,000 device-history records. The background isolate does not fetch live Firestore data; foreground activity refreshes the snapshot. Android permission and scheduling affect delivery.
- Enable Android notification access again after upgrading the listener in More → Payment detection. Supported bank, messaging and UPI credit alerts are captured by ReceiptListener into device-private SQLite. Notifications → Payments shows access state, active rescan, reconnect, duplicate warnings, dismissal and manual allocation. Clearing an alert does not erase a stored receipt. Missed alerts already dismissed cannot be recovered via rescan. No SMS inbox permission. Local receipt history including dismissed references remains until app data is cleared or the app is removed. Use on a trusted shop device.
- WhatsApp cards preview editable text and open `wa.me` via `url_launcher`; the user sends it. The Flutter app does not embed a bearer token or silently send. `whatsapp-reminders/` is a separately deployable Node service.

## UI, invoices and shop identity

`lib/core/theme/app_theme.dart` defines Midnight violet `#5741CB`, lavender `#BBAAFF`, light canvas `#F7F6FF`, dark canvas `#09091D`, Roboto, Material 3, spacing 4/8/12/16/24/32, 16-pixel control and 22-pixel card radii. `glass_design.dart` provides restrained glass surfaces and pill controls. Maintain contrast in both themes and horizontal scrolling for spreadsheet tables; see `docs/flutter-design-system.md`.

Rental invoices display S.A Traders, `Vijayanagaram, Gandhi Street, Medavakkam, Chennai`, phones `7904846694 / 9790894776`, customer/site, selected cycle dates, item/qty/amount, payments, pending and configurable terms (`settings/terms_invoice`). An upcoming cycle is an **advance preview** and is not added to due until it starts. PDF/image export shows unpaid earlier periods of this bill and the total through the selected cycle. Upcoming previews separate current debt and estimated renewal. Deposits stay separate. Column Box invoices show item/qty/amount, size beneath box names, transport/labour/advance/balance; no per-piece rates.

## Tests and safe changes

- `test/billing_calculator_test.dart`: legacy parity for rates, dates, cycles, transport, pending, returns.
- `test/bill_detail_view_test.dart`: read-only cycle allocation, partial and legacy payments, unmatched credit, and event rent explanation without changing hydrated totals.
- `test/grouped_returns_test.dart`, `test/history_backup_test.dart`: cross-bill allocation, correction/ledger and backup behavior.
- `test/material_holdings_test.dart`: separate bill rows, returns, closed-bill exclusion, customer grouping, single-cycle rent without transport, narrow-screen table and full-width shareable paper.
- `test/column_box_bill_test.dart`: Column Box calculations/models. Other `test/` files cover navigation, entry sheets, invoice styling, dates and dashboard.
- Legacy `tests/` and `whatsapp-reminders/test/` cover those separate runtimes.

For every feature: update schema/formulas and screen behavior here; add focused financial parity tests where needed; move roadmap status only after implementation; run format/analyze/tests; verify the signed APK when requested. Never overwrite an existing bill number or turn file restore into an undocumented merge. Keep credentials, signing keys and customer data out of commits.

## Roadmap and open decisions

These are **proposed follow-ups, not shipped features or release promises**. Update their status when a request is completed.

| Priority | Follow-up | Acceptance direction |
| --- | --- | --- |
| High | Harden Firestore authorization | Test the proposed staff/admin rules on an emulator before deployment. No multi-shop isolation. |
| High | Safer large backup restore | Design staged recovery for imports over 500 writes. |
| Medium | Combined customer payment allocation | Original receipt and manual allocation available. Linked correction workflow pending. |
| Medium | Fresh background reminder data | Define safe refresh/sync when offline or a bill changes on another phone; current task uses cached data. |
| Medium | Second-frontend parity dataset | Add anonymized historical bills, split returns, edits and legacy payments for website/other-app output comparison. |
| Medium | Column Box dated partial-payment history | Current model has advance and aggregate `amountPaid` plus mark-paid; add installments/audit only after defining behavior. |
| Later | Additional native platforms | iOS/web are not scaffolded; register Firebase apps, adapt permissions/sharing/printing and test before claiming support. |

**Default documentation rule:** Every future project update must update this README in the same commit/PR: shipped feature status, affected screens, Firestore fields, calculations, tests, setup/build and roadmap. For maintenance-only work add a changelog entry explaining the change. `AGENTS.md` makes this the default for coding agents. This is a living specification, not an automatic reflection of uncommitted code.

## TEST build and Tamil display
On test-apk run Build S.A Traders TEST APK. The ARM64 release-mode artifact uses com.satraders.billing.test, sa-traders-test and the runner debug certificate. More → About shows installed version. Different runner certificates can prevent upgrades.
More → Language / மொழி chooses the app language and independently chooses English, Tamil or both for invoices, receipts and WhatsApp reminders. English is the default and fallback for untranslated text. Money, IDs and original English data stay unchanged. Tap the translate icon on invoices or receipts to review spelling suggestions before saving. Aliases use the signed-in UID and exact English name/site pair in local preferences. They are device-only, outside Firestore backups. Tamil rental and Column Box PDF shares use rendered sheets. Check long bills before printing. Custom notes and terms stay as entered.

## Documentation changelog

- TEST 2.6.1+37 synced production 54013b9, including daily or one-time shutters and staging. Added Tamil display preferences, spelling review and language tests.

- Corrected the numeric input check for Column Box live estimates.

- 2027-01-02: Added per-size shutter and staging charges to Column Box entry, totals and invoices.

- Bill → Materials shows one physical piece-count summary with totals and Returns / Deliveries buttons. Dated histories distinguish first and added deliveries, including timber sizes. Share statement exports the selected bill as PDF, image pages or print. All customer bills keeps the separate customer holdings view. No database, rent, setup or signing changes.

- Payable input validates positive amounts to two decimal places before saving.

- Notifications → Payments → Assign or split and manual customer splits support one third-party payable alongside several bill payments and customer credit. The existing settings split receipt stores optional payable {name, mobile, reason, amount, due, status, paid_at, paid_by}. The amount is excluded from rent and credit. Home → Money to give and More → Payables show pending and paid entries. Mark as paid records a completed transfer with no cash-book expense or money movement.
- Rental and custom payment history opens individual or overall receipts, shareable as PNG or PDF through the system share sheet, with printing. Received includes the full transfer once per receipt on the selected bill. Only its applied portion counts toward that bill. Current balance and total paid are as of viewing. Notification capture dates use shop time and statement rows use the imported date. No changes to signing or rental formulas.

- Rental Charges groups outbound and inbound trips, rates and live subtotals in responsive cards. Handling and refundable deposit remain separate. Custom bills and slips use a five-second confirmation countdown with Undo and Delete now, independent of notification duration. Column Box undo expires automatically. No changes to billing calculations, Firestore fields or signing.

- Android native offline capture replaces the live Flutter notification subscription. Existing local suggestions migrate on startup. A CSV review accepts UTF-8 comma-separated Date (dd/MM/yyyy, dd-MM-yyyy or yyyy-MM-dd), Credit, Reference (6–40 letters/digits/dashes/underscores) and optional Narration, up to 5,000 rows and 2 MB. Only import incoming transactions for this shop. Known local references are skipped. Similar amount and time pairs require review. Statement allocations use the statement date. No automatic posting, new cloud collections or changes to rent.

- Home search opens all bill types. Inventory is on Home and More. Create opens rental, custom, column box, delivery, return or collection workflows. Swipe an open unsettled rental right to edit, pull to refresh and use Undo during the shared delete control's five-second delay.
- More offers optional Android 11+ biometric or device credential unlock on launch and after backgrounding. Keep a device credential enrolled. Network status reflects Android connectivity, not confirmation of cloud writes.
- Refined dark surfaces, typography, loading placeholders and section colours. Summary expands earlier balances. Statements use existing allocations and show any reconciliation adjustment on the latest bill. No schema, payment posting or signing changes.

- Home → Collection Centre searches open rental bills by name, number, site or phone. Age uses the oldest unpaid cycle start in shop time. Filter today, 1–7 days, 8+ days, paid or projected next starts within seven days with material outside. Call or review a WhatsApp draft manually, open payments or inspect holdings. Existing scheduled notifications are unchanged.
- Materials shows colour-labelled initial, additional, returned and outstanding pieces per item and in total. No changes to stored fields, rent, payment allocation, setup or signing.

- Consolidated customer contact details in the bill header. Separated dashboard, material and cycle expansion state from scroll offsets and added an empty activity message.

- Production Flutter update: Materials expands physical movement totals (initial + additions − returns), separately from cycle quantities. Customer tabs are Bills, Materials, Ledger (including deposits), Receipts. Home adds rental attention, physical availability, daily activity and six-month collections. Added confirmed custom bill and slip deletion (permanent, does not reverse linked activity), visible Box delete with Undo, tinted headings and rate editor lifecycle fix. Payment suggestions queue locally for Paytm and Kotak with balance filtering and manual assignment. Notification setup follows first frame. No schema, rules or signing changes.

### 2.6.0 (36) · Mobile workspace and accounts
- Handle missing stock maps and preserve tap feedback inside shared surfaces.

- Slate and indigo light/dark surfaces, standard navigation and shared compact account rows. Home includes a Reports shortcut. Customers combines rentals, unconverted shop and column box bills by exact mobile digits. Missing numbers remain separate. The statement lists balances by type. Payments are dated where available with shareable allocation receipts, box totals, separate split receipts and a deposit register. Refunds remain part of settlement only.
- Split receipt suggestions follow displayed order and cap each cycle and bill in paise. Review before saving. Return sheets can fill the selected bill or all matching open bills including wood. Review remaining quantities and excess payments before confirming.
- Inventory filters by customer, site, bill or equipment. Stock alerts flag unknown counts, shortages and 10% or less remaining per item or wood size.
- Reports filter dated rental and shop payments and expenses by day or month, group receipts by method and export CSV. Current balances include box bills. Net collections exclude undated box payments, refundable advances and unapplied credits. No schema or rent changes.

### 2.5.1 (35) · Custom invoices and phone layouts

- Custom bill review, details and image invoices separate rent, one rent as advance, transport, loading and unloading. Open Invoice then Share image. No data migration or change to totals.
- Each expandable section in View Bill stores its state separately from the scroll position. Inventory separates On rent and Stock. Below 840 logical pixels, bills show compact quantity labels and a totals summary. Reminder actions share one aligned row.


### 2.5.0 (34) · Collections and recovery

- Tap Outstanding or Receive for open rental balances, largest first. Issue and Return launch the selected bill movement. Unsettled bills keep all three actions across tabs. Payments shows prior payment corrections.
- New rental bills can copy name, phone and site from rental history. Quantity taps select existing values and Charges shows a live first-cycle estimate. Shared controls, cards, tabs and lists use consistent spacing. Invoice images and A4 PDFs show rates, and PDFs include bill, cycle and page footers.
- Under Backup & restore, admins can enable daily local copies per account. While online the app checks on opening, resuming and hourly in the foreground. Each new day reads all ten collections from the server. Validated copies rotate after three successful days in Android private no-backup storage. Uninstall or clearing storage removes them. Export off-device separately. To recover, export a dated copy then choose its JSON in Import. Manual export requires connectivity. Restore checks server contents again against the saved recovery data before batching. Pause concurrent work throughout, as collection reads are sequential and the check is not a transaction. Existing 500-write limit applies.
- No new database, schema, or monetary rules. Added parity, invoice, navigation and recovery tests.

- View Bill navigation update (pending device verification). Summary shows balances and customer details. Cycles lists each period once. Materials groups returns, additions and statements. Payments contains receipt history. Billing rules and Firestore fields are unchanged.

- 2026-11-17: Adjusted Bill Details widget checks to verify actions in their new quick-action position and the fetched bill's amount card; the old assertions targeted offscreen content. No app logic changed in this follow-up.
- 2026-11-17: Reorganized rental Bill Details around pending periods, per-cycle status/payment/invoice actions, customer-wide open-bill pending, a unified material timeline and a compact quick-action section. Edit/close/delete moved to the bill options menu. No Firestore fields or billing formulas changed.
- 2026-11-16: Pinned Java 17 in the Flutter GitHub Action after the runner default changed to Java 25 and blocked Gradle 8.14.3 APK assembly; the earlier commit's Flutter analysis and 41 tests passed.
- 2026-11-16: Added active one-cycle rent per bill and its total to the customer material photo statement, excluding transport and cumulative balances.
- 2026-11-13: Corrected the material statement column widths after the narrow-screen widget test exposed a 2-pixel overflow.
- 2026-11-13: Moved customer material details from the Bill Details page to a button and shareable statement screen; removed table selection boxes in Inventory.
- 2026-11-13: Replaced the short Flutter note with the full handoff, including per-bill customer/Inventory tables, Column Box, returns, schema, calculations, reminders, UI, release and roadmap.

### 2.1.0 (29) · Development changes
- Customers groups rental bills by mobile digits. From the ledger, review a WhatsApp message or manually allocate a payment across the selected phone’s rental cycles and custom bills. Original receipt snapshots are in settings with payment_receipt keys. Check corrections against payment history. Manual and detected entries must not be recorded twice.
- Cash book totals dated rental and custom payments less expenses (id, note, amount, date, by). Inventory adjustments use stock_movements keyed by id. Both collections are included in new exports.
- Teal theme, Indian currency grouping, five destinations, links to custom and column bills from Bills. Android version follows pubspec. Existing rent formulas retained. Rental calculations use India calendar days. Transactions reject stale bill saves and reused IDs. Test on a staging account before live use.

- Closure now checks outstanding wood, materials and balances. Confirm a completed external refund for a deposit before password confirmation. The embedded settlement records date, paid and deposit_refunded. No funds move automatically. Deposit offset is deferred.
- Inventory saves compare against the loaded snapshot and record before/after quantities with adjustment reason, date and user. Reload after concurrent changes. Restore requires admin and a recovery export. See setup for proposed Firebase roles.

### 2.1.0 (30) · Unified bills
- Bills opens rental records first. All, Rental, Custom and Column selectors share search and payment filters. Home links to customer payments and inventory.
- New rental review warns about unverified or insufficient catalog stock. This is an advisory check for the six piece-count items. Wood remains size-based.
- Materials can share a text issue slip for the initial load and a text slip for each addition or return. These reflect the bill history and are separate from numbered transport documents. A grouped return has one slip per bill allocation.
- Added narrow navigation, customer-ledger and cash-book widget tests. Device, live Firebase and rules verification remain separate.

### 2.2.0 (31) · Midnight
- Default appearance is dark when there is no saved theme. Existing light, dark and system preferences remain available under More. Shared controls, surfaces, navigation and form accents use violet.
- Home shows outstanding active rental charges and today's dated rental receipts, with New bill, Receive, Issue and Return shortcuts. Select an open bill to reach Materials. Recent open bills sort newest first.
- Bill details keeps its four tabs. Receive payment and Return items stay within reach on unsettled bills. The progress bar represents paid share of total charges. No schema, financial calculation or permission changes.
- Phone tests check that shortcuts and persistent actions can be tapped.

### 2.4.0 (33) · Customer accounts and documents

- Customers and custom shop bills now use searchable rows with All, Due and Settled filters. Open an account for payments, WhatsApp, materials and separate bills, payments and split receipts tabs. Custom details show nonzero items, both existing rent charges, handling and payment corrections on a full screen.
- Delivery, return, challan and custom creation share Details, Materials and Review steps. Use Back to edit before saving. Wood accepts expressions like `6*7+7*5` (77 ft). Reports allow more height for totals. No storage or calculation changes.

### 2.3.0 (32) · Rental workflow and invoice
- Customer, Materials, Charges and Review replace the long rental form. New bills can save one local draft per signed-in user on this device. Load with the restore icon. The draft includes customer information and is cleared on matching bill creation.
- Equipment and Wood & runner use separate selectors. Wood accepts length times pieces, e.g. 6*7+7*5 gives 12 pieces, 77 feet and ₹1,386 at ₹18/ft. Charges display outbound/inbound trips, handling and the separate refundable deposit.
- Bill Materials shows issued quantities including additions, returned quantities, current pieces, wood sizes and expandable unused items. The primary action here is Issue items. Other tabs retain Receive payment.
- White rental invoice, charcoal text, bronze headings and aligned numeric columns for preview, PNG and A4 PDF. The PDF uses Rs for currency. No per-item rates, rent changes, Firestore migrations or new permissions.

- TEST: Connected live language updates and local name editing across document previews.
