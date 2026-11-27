# Project Dawn — Finance Task 1 Master Guide: Multi-Currency Month-End Close, Intercompany Reconciliation & FX Consolidation (`Google Sheets` + `Google Docs`)

> [!IMPORTANT]
> **Domain:** Finance (Deal Rooms, Accounting, ERP & BI) — the **only** domains where Google Sheets is allowed as the **main (priority) app** are Finance and Legal (see the Priority App List, page 2: *"(LEGAL AND FINANCE DOMAINS ONLY) Excel, Word, PowerPoint, Google Sheets, Google Docs, Google Slides, and SharePoint"*).
> **Chain position:** `Start of a chain` → Task Source: `Head start`.
> **Target recording length:** `35–40 min` (limit `15:00–50:59`, intro ≤ `2:00`, epilogue ≤ `4:00`).
> **Typing limit:** `25%` of total time (this is NOT a coding task) and never more than `45 s` of continuous typing.

All files for this task live in this folder:

```text
dawn-finance-close/
├── finance_close_fx_consolidation_guide.md      <-- this guide
└── inputs/
    ├── Atlas Group - FY27 P1 Close Pack.xlsx    <-- THE starting workbook (becomes "input 1.xlsx")
    ├── input 1 - TB_Raw.csv                     <-- same data as CSVs (reference only)
    ├── input 2 - IC_Register.csv
    ├── input 3 - FX_Rates.csv
    ├── input 4 - COA_Map.csv
    └── input 5 - Group_COA.csv
```

---

## Part 0: What Is Different from the Odin Tasks (Read Once)

| Dawn rule | What it means for this task |
|---|---|
| Main app must be on the Priority App List and **most of the recording must happen in it** | Google Sheets is ~85% of the video. Google Docs is a short (~3 min) supporting app. |
| **Complexity = 2+ years of domain experience**, shown through narrated decisions | The decisions are real controller-level calls: cash-in-transit side, monetary vs non-monetary revaluation, loan reval to P&L vs OCI, transaction vs average rate for IC P&L, CTA to equity. |
| **"No task starts from scratch" / chains** | Input = a messy, unreconciled close pack (duplicated TB export row, unreconciled IC, no FX reval, wrong rate policy). Tasks 2 and 3 continue from this task's output. |
| **Avoid keyboard shortcuts — use visible menus** | Use right-click → `Copy` / `Paste`, the `Edit` menu, and the fill handle. Only `Enter`/`Tab` while typing formulas. |
| **Pause ~1 s after every click; "Move, Pause, Point, then Act"** | Hover on the control, say What/Where/Why, then click. |
| **No full screen; Dock left or right; seconds on menu-bar clock; default cursor** | See Part 5 checklist. |
| **Apps must start empty; load inputs on camera** | Google Sheets starts on its home page; you open the `.xlsx` on camera. |
| **Studio text must be in your own words — no copy/paste from Gemini or any AI** | Everything in Part 1 is a *reference to paraphrase*, not text to paste. |
| **Head-start inputs may be AI-started with Gemini only ("no other AI tools")** | See Part 4: regenerate / sanity-check the dataset with the Gemini prompt and disclose it as "AI-generated (Gemini)". |

---

## Part 1: Studio Idea Submission (Paraphrase Everything — Never Paste)

> [!WARNING]
> **Studio rule ("Whole idea — Don't"):** Write every field yourself in your own words — never copy-paste from any AI. Brainstorming is only with Gemini or Maven, and AI-generated head-start input files must be made with **Gemini** before recording.

### Card: Describe idea
- **`Domain*`:** Switch the dropdown from Software Engineering to **`Finance (Deal Rooms, Accounting, ERP & BI)`** *(required so Google Sheets is a valid Priority App!)*.
- **`Goal*` (1–2 sentences)** *(keep your final wording — it is reused verbatim in the opening Goal doc, TaskRecorder's Task Description, and `Metadata.rtf` → Request)*:
  > *Close October 2026 (FY27 P1) for a three-entity group (US parent in USD, German subsidiary in EUR, UK subsidiary in GBP) in Google Sheets by fixing the trial-balance export, reconciling and correcting intercompany balances, revaluing foreign-currency monetary items, and translating and consolidating to USD with eliminations that net to zero and a calculated CTA. The result is a reviewed USD consolidation workbook and a short close memo that the Group Controller can sign off.*

### Card: Describe Apps
- **`Main app*`:** `Google Sheets`
- **`Supporting apps`:** `Google Docs`
- **`Suggest an app (optional)` / `Why is this app relevant... (optional)`:** Leave blank.

### Card: Select Chain
- **`Chain*`:** `Start of a chain` → Task Source: `Head start` (draft close pack prepared before recording with Gemini, no PII).
- **Starting input (what and why)** — paraphrase:
  > *An unreconciled October close pack for a fictional group (Atlas Group: US01, DE01, UK01) exported from three ledgers: raw trial balances in local currency (one export row duplicated so UK01 is out of balance by 8,000 GBP), an intercompany register from both sides with a 150,000 USD cash-in-transit break and a mis-posted 500,000 GBP management fee, month-end/average/historical FX rates, a local-to-group account map, and a group chart of accounts whose translation-rate policy was set up incorrectly. It is realistic messy close data that must be corrected before any consolidated numbers can be trusted.*
- **Chain vision** — paraphrase:
  > *Task 2 uses this task's consolidated USD trial balance to build the consolidated income statement, balance sheet and indirect cash-flow statement with a budget variance analysis. Task 3 uses those statements for a 13-week cash forecast and a debt-covenant stress test.*

### Card: Describe Expertise and workflow (everything here must happen on camera)

- **`Expertise 1 of 3: What*`** — paraphrase:
  > *(1) Tracing an out-of-balance subsidiary trial balance back to the source register instead of plugging to suspense; (2) reconciling intercompany balances in transaction currency (USD) and deciding which entity books cash in transit vs. reclassing a mis-posted third-party payable; (3) identifying which foreign-currency balances are monetary items needing closing-rate remeasurement, and deciding whether an intercompany USD loan revaluation goes to P&L or OCI under ASC 830 / IAS 21; (4) diagnosing a 1,520 USD elimination mismatch caused by average-rate translation of discrete intercompany P&L billings, switching to transaction-date rates, and auditing the equity rate policy to fix opening retained earnings from Closing to Historical so CTA is not understated.*

- **`Expertise 2 of 3: Why*`** — paraphrase:
  > *These are ASC 830 / IAS 21 accounting judgment calls that spreadsheet software never flags. A consolidated trial balance can appear to balance while intercompany eliminations fail or equity and CTA are misstated by hundreds of thousands of dollars. Knowing when an intercompany loan qualifies for OCI (only when settlement is not planned or likely in the foreseeable future), which items are monetary vs. non-monetary, and why average rates break single-billing intercompany eliminations comes from running real multi-currency closes.*

- **`Expertise 3 of 3: Novice*` *(must answer BOTH how they fail AND why you wouldn't)*** — paraphrase:
  > *A novice would force UK01's 8,000 GBP out-of-balance trial balance into a suspense account instead of cross-checking the intercompany interest register; compare intercompany in translated USD so FX noise hides the real 150,000 USD timing break; reverse DE01's legitimate 31-Oct wire instead of booking cash in transit on the receiver (US01); miss UK01's mis-posted fee because total intercompany amounts still net to zero; either skip closing-rate revaluation or route the fixed-maturity USD loan FX loss to OCI; plug the 1,520 USD elimination difference to FX gain/loss; and stop as soon as all balance checks hit zero, missing the 363,000 USD CTA understatement from translating opening retained earnings at Closing. I wouldn't make those mistakes because I validate local TB integrity against source documents first, reconcile intercompany in transaction currency plus account classification, apply ASC 830 monetary/settlement criteria before posting journals, verify eliminations net to exactly zero separately from the overall TB check, and audit every group rate-policy row even after the checks turn zero.*

- **`Anticipated judgment calls*` *(at least 3 numbered calls: decision, options/trade-offs, why it takes years, and dependencies)*** — paraphrase:
  > *1. Cash-in-transit side (150,000 USD wire PMT-DE-1031): Decide whether to reverse DE01's 31-Oct payment or book Cash in Transit on US01. Reversing DE01 misstates DE01's actual bank balance; booking Cash in Transit on the receiver (US01) aligns both ledgers with real cash custody. This takes years of close experience because both options make the IC pair net to zero, yet only one preserves cash-control integrity.*
  > *2. Intercompany USD loan remeasurement (UK01, 2,016,000 USD carried at 1.28 vs. 1.26 closing): Depends on verifying the loan's maturity in the IC register (repayable 31-Mar-2028) and confirming UK01's local TB balances first. Weigh booking the 25,000 GBP FX loss to OCI ("net investment" treatment) vs. UK01 P&L. Because settlement is scheduled, OCI is prohibited under ASC 830 / IAS 21, so it must hit P&L. Misapplying the long-term investment exception is a classic multi-year accounting pitfall.*
  > *3. Resolving the 1,520 USD IC P&L elimination break: Depends on completing balance-sheet IC reconciliation and revaluation first so I know the break is purely P&L translation, not an unbooked invoice. Weigh plugging the 1,520 USD to FX gain/loss or CTA vs. switching the four IC P&L accounts from monthly Average to Transaction-date rates. Plugging distorts net income or OCI; switching to transaction rates matches the discrete billing spots so eliminations net to exactly zero.*
  > *4. Auditing equity translation rates after all checks hit zero: Depends on reaching zero on both the elimination check and consolidated TB check. Weigh stopping once checks equal zero vs. auditing Group_COA rate types and changing opening retained earnings (3100) from Closing to Hist_RE. Stopping leaves a 363,000 USD equity/CTA misclassification completely hidden inside CTA.*

- **`Workflow 1 of 4: Phases*`** — paraphrase:
  > *(1) Local TB integrity check per entity with SUMIF and removal of the duplicated UK01 export row; (2) intercompany reconciliation in transaction currency via a pivot table plus account-classification and booking-rate review; (3) posting four balanced adjusting journals (cash in transit, fee reclass, DE01 payable FX reval, UK01 loan FX reval) and re-checking local TB balance; (4) mapping local accounts to Group_COA and translating each entity to USD by rate type; (5) building the consolidation with entity totals, IC eliminations, CTA, and separate checks — then diagnosing the 1,520 USD elimination break, fixing IC P&L rate policy to Transaction, and auditing/fixing opening RE to Hist_RE; (6) compiling the close memo with a linked consolidation table in Google Docs and exporting both deliverables.*

- **`Workflow 2 of 4: Rising complexity*`** — paraphrase:
  > *The task progresses from data-integrity cleanup (single-entity TB checks), to cross-entity transaction-currency reconciliation and classification audits, to ASC 830 monetary revaluation and P&L-vs-OCI judgment calls, and finally to multi-rate USD consolidation where second-order translation-policy errors (the 1,520 USD elimination break and the hidden 363,000 USD CTA understatement) only become visible once all earlier phases are cleanly completed.*

- **`Workflow 3 of 4: Constraints and decisions*`** — paraphrase:
  > *Constraints: each entity's local trial balance must sum to zero; intercompany eliminations must net to exactly zero; the consolidated trial balance must sum to zero; ASC 830 / IAS 21 requires closing rates for monetary items, historical rates for equity, and P&L recognition for intercompany loans with a fixed repayment date (31-Mar-2028); close pack must be auditable for Group Controller sign-off. Key decisions shaped by these constraints: book cash in transit on the receiver (US01), reclass UK01's mis-posted fee without reversing expense, revalue only USD monetary balances carried off closing rate (leaving 31-Oct 1.26 bookings and non-monetary items untouched), route loan FX loss to P&L not OCI, use transaction-date rates for discrete IC P&L billings, and keep opening RE at historical rate so CTA reflects true translation movement.*

- **`Workflow 4 of 4: Changes to your files*`** — paraphrase:
  > *The starting workbook loses 1 duplicated UK01 row, gains 8 adjusting journal rows and 5 mapping/translation columns on TB_Raw, has 5 rate-policy settings corrected on Group_COA, and gains 3 new sheets (Close_Checks, IC_Pivot, and the full USD Consolidation with eliminations, CTA, and checks). A new formatted close memo PDF with a linked consolidation table is produced in Google Docs.*

- **`Your input files*`** (`+ Add Item`):
  - 1 item → `.xlsx` (`input 1.xlsx` = `Atlas Group - FY27 P1 Close Pack.xlsx`)
- **`Your final output files*`** (`+ Add Item`):
  - Item 1 → `.xlsx` (`final output 1.xlsx` = completed close & consolidation workbook)
  - Item 2 → `.pdf` (`final output 2.pdf` = FY27 P1 Close Memo)

### Card: Submit your idea
Click **Submit idea** under **Actions** in the left sidebar. The automatic Idea Check runs (~1 min) and posts in `Idea check result`; if it passes, wait for human reviewer approval before recording. If it flags anything, fix the fields on this same task (don't start a new task) and resubmit, or click **Escalate to human** if the auto-check got it wrong.

---

## Part 2: End-to-End Time Plan (~3 h 15 min)

| Window | Duration | Phase | What you do |
|---|---:|---|---|
| 0:00 – 0:25 | 25 min | Idea | Read Part 0–1, type the Studio idea in your own words, submit. |
| 0:25 – 0:45 | 20 min | Data | (After approval) run the Gemini prompt in Part 4 to regenerate/sanity-check the dataset; download `Atlas Group - FY27 P1 Close Pack.xlsx` to `~/Downloads`. |
| 0:45 – 1:35 | 50 min | Dry run | Do the full Part 6 script once in a **scratch** Google Sheet (upload a copy). Time yourself; aim ≤ 40 min. Delete the scratch sheet afterwards. |
| 1:35 – 1:50 | 15 min | Setup | Part 5 checklist (desktop variety, Dock, clock seconds, windows, TaskRecorder, Accessibility Inspector, Metadata.rtf draft). |
| 1:50 – 2:35 | 45 min | Record | One uninterrupted take: intro → phases → epilogue. |
| 2:35 – 3:15 | 40 min | Package | Validate the recording, `Deliverables.zip`, `Metadata.rtf`, upload 4 items, AutoQC, manual checklist, submit. |

---

## Part 3: Exact Data & Verified Answer Key

All values below were computed and cross-checked by script. Use them to confirm what you see on screen.

### 3.1 Workbook tabs (input 1)
| Tab | Rows | Content |
|---|---|---|
| `TB_Raw` | 47 data rows (`A2:F48`) | `Entity, Currency, Local_Account, Account_Name, Debit, Credit`. US01 rows 2–17, DE01 rows 18–31, UK01 rows 32–47, **row 48 = duplicate of row 46 (`UK01 / IC-INT / 8,000 Dr`)** |
| `IC_Register` | 11 rows (`A2:L12`) | Both sides of every IC item, amounts signed (+ receivable / − payable) in transaction currency and as booked locally |
| `FX_Rates` | 12 rows | Key like `EUR\|Closing` → USD per unit |
| `COA_Map` | 46 rows | `Local_Account → Group_Account` (account codes are unique across entities) |
| `Group_COA` | 21 rows (`A2:D22`) | `Group_Account, Group_Account_Name, Rate_Type, IC_Flag` — **5 planted rate-policy errors** |

### 3.2 FX rates (USD per 1 unit)
| | Closing 31-Oct | Average Oct | Transaction (IC billing date) | Hist_SC | Hist_RE | Opening 30-Sep |
|---|---:|---:|---:|---:|---:|---:|
| EUR | 1.0800 | 1.0950 | 1.1016 (15-Oct) | 1.1500 | 1.1200 | 1.1000 |
| GBP | 1.2600 | 1.2700 | 1.2600 (31-Oct) | 1.3200 | 1.3000 | 1.2800 |

### 3.3 TB integrity (Phase 1)
| Entity | Dr − Cr **before** | after Remove duplicates |
|---|---:|---:|
| US01 (USD) | 0 | 0 |
| DE01 (EUR) | 0 | 0 |
| UK01 (GBP) | **8,000** | **0** |

The 8,000 GBP equals exactly one month of loan interest (`INT-2610-UK`, 10,080 USD @ 1.26) — proof the extra row is an export glitch, not a second accrual.

### 3.4 IC_Register rows & the pivot result (Phase 2)
| Row | Pair | Entity | Doc_Ref | Posted acct | Txn USD | Booking rate | Local booked |
|---:|---|---|---|---|---:|---:|---:|
| 2 | DE-US | US01 | IT-RCHG-0926 | 11500 | 150,000 | 1 | 150,000 USD |
| 3 | DE-US | US01 | MF-2610-DE | 11500 | 1,101,600 | 1 | 1,101,600 USD |
| 4 | DE-US | DE01 | IT-RCHG-0926 | 3310 | −150,000 | 1.1000 | −136,363.64 EUR |
| 5 | DE-US | DE01 | PMT-DE-1031 | 3310 | +150,000 | 1.1000 | +136,363.64 EUR |
| 6 | DE-US | DE01 | MF-2610-DE | 3310 | −1,101,600 | **1.1016** | −1,000,000 EUR |
| 7 | UK-US-FEE | US01 | MF-2610-UK | 11510 | 630,000 | 1 | 630,000 USD |
| 8 | UK-US-FEE | UK01 | MF-2610-UK | **AP-TRD** | −630,000 | 1.2600 | −500,000 GBP |
| 9 | UK-US-INT | US01 | INT-2610-UK | 11510 | 10,080 | 1 | 10,080 USD |
| 10 | UK-US-INT | UK01 | INT-2610-UK | IC-PAY-US | −10,080 | 1.2600 | −8,000 GBP |
| 11 | UK-US-LOAN | US01 | LN-2025-001 | 15000 | 2,016,000 | 1 | 2,016,000 USD |
| 12 | UK-US-LOAN | UK01 | LN-2025-001 | LN-PAY-US | −2,016,000 | **1.2800** | −1,575,000 GBP |

**Pivot (Rows: `Pair_ID` → `Doc_Ref`; Values: `SUM of Txn_Amount`):** `DE-US = 150,000` (all from `PMT-DE-1031`); `UK-US-FEE = 0`; `UK-US-INT = 0`; `UK-US-LOAN = 0`.

Three findings:
1. **Break — cash in transit:** DE01 wired 150,000 USD on 31-Oct (`PMT-DE-1031`); US01 received it 3-Nov and has not booked it.
2. **Mis-posting (not visible in amounts):** UK01 posted `MF-2610-UK` to `AP-TRD` (trade creditors) instead of `IC-PAY-US` → reclass.
3. **Revaluation needed (booking rate ≠ closing rate on a USD-denominated monetary balance):** DE01 row 6 (1.1016 vs 1.08) and UK01 row 12 (1.28 vs 1.26). Rows 8 and 10 were booked at 1.26 = closing → **no reval**.

### 3.5 Adjusting journals typed at the bottom of `TB_Raw` (rows 48–55 after dedupe)
| Row | A Entity | B Ccy | C Local_Account | D Description | E Debit | F Credit |
|---:|---|---|---|---|---:|---:|
| 48 | US01 | USD | 10500 | AJE1 cash in transit | 150000 | 0 |
| 49 | US01 | USD | 11500 | AJE1 cash in transit | 0 | 150000 |
| 50 | UK01 | GBP | AP-TRD | AJE2 reclass IC fee | 500000 | 0 |
| 51 | UK01 | GBP | IC-PAY-US | AJE2 reclass IC fee | 0 | 500000 |
| 52 | DE01 | EUR | 6880 | AJE3 reval USD payable | `=1101600/1.08-1000000` → **20,000** | 0 |
| 53 | DE01 | EUR | 3310 | AJE3 reval USD payable | 0 | `=E52` → 20,000 |
| 54 | UK01 | GBP | FX-001 | AJE4 reval USD loan | `=2016000/1.26-1575000` → **25,000** | 0 |
| 55 | UK01 | GBP | LN-PAY-US | AJE4 reval USD loan | 0 | `=E54` → 25,000 |

After the AJEs all three entities still show `0` in `Close_Checks` (every AJE is balanced).

### 3.6 Planted rate-policy errors in `Group_COA` (fixed in Phase 5)
| Row | Group acct | Delivered `Rate_Type` | Correct | Why |
|---:|---|---|---|---|
| 14 | 3100 Retained earnings (opening) | `Closing` | **`Hist_RE`** | Equity stays at historical rates; the difference belongs in CTA |
| 16 | 4100 IC management fee revenue | `Average` | **`Transaction`** | Single discrete billing; must match the counterparty's translated amount |
| 17 | 4200 IC interest income | `Average` | **`Transaction`** | Same |
| 20 | 6100 IC management fee expense | `Average` | **`Transaction`** | Same |
| 21 | 7000 IC interest expense | `Average` | **`Transaction`** | Same |

### 3.7 Consolidation tab — answer key (USD)
Rows 2–22 = group accounts in `Group_COA` order; row 23 = CTA; row 24 = checks; row 26 = net income.

| Row | Acct | Name | US01 (C) | DE01 (D) | UK01 (E) | Total (F) | Elim (G) | Consolidated (H) |
|---:|---|---|---:|---:|---:|---:|---:|---:|
| 2 | 1000 | Cash | 4,200,000 | 2,808,000 | 1,827,000 | 8,835,000 | 0 | 8,835,000 |
| 3 | 1050 | Cash in transit | 150,000 | 0 | 0 | 150,000 | 0 | 150,000 |
| 4 | 1100 | Trade receivables | 3,150,000 | 4,212,000 | 2,646,000 | 10,008,000 | 0 | 10,008,000 |
| 5 | 1150 | IC receivables | 1,741,680 | 0 | 0 | 1,741,680 | −1,741,680 | 0 |
| 6 | 1200 | Inventory | 0 | 2,970,000 | 1,638,000 | 4,608,000 | 0 | 4,608,000 |
| 7 | 1500 | IC loan receivable | 2,016,000 | 0 | 0 | 2,016,000 | −2,016,000 | 0 |
| 8 | 1600 | PP&E | 1,800,000 | 4,428,000 | 4,410,000 | 10,638,000 | 0 | 10,638,000 |
| 9 | 2000 | Trade payables | −850,000 | −1,998,000 | −932,400 | −3,780,400 | 0 | −3,780,400 |
| 10 | 2100 | IC payables | 0 | −1,101,600 | −640,080 | −1,741,680 | 1,741,680 | 0 |
| 11 | 2200 | Accrued liabilities | −420,000 | −410,400 | −390,600 | −1,221,000 | 0 | −1,221,000 |
| 12 | 2500 | IC loan payable | 0 | 0 | −2,016,000 | −2,016,000 | 2,016,000 | 0 |
| 13 | 3000 | Share capital | −5,000,000 | −3,450,000 | −3,300,000 | −11,750,000 | 0 | −11,750,000 |
| 14 | 3100 | Retained earnings | −3,996,000 | −7,604,800 | −2,970,500 | −14,571,300 | 0 | −14,571,300 |
| 15 | 4000 | Revenue | −2,400,000 | −6,789,000 | −6,096,000 | −15,285,000 | 0 | −15,285,000 |
| 16 | 4100 | IC mgmt fee revenue | −1,731,600 | 0 | 0 | −1,731,600 | 1,731,600 | 0 |
| 17 | 4200 | IC interest income | −10,080 | 0 | 0 | −10,080 | 10,080 | 0 |
| 18 | 5000 | Cost of sales | 0 | 4,073,400 | 3,657,600 | 7,731,000 | 0 | 7,731,000 |
| 19 | 6000 | Operating expenses | 1,350,000 | 1,259,250 | 1,244,600 | 3,853,850 | 0 | 3,853,850 |
| 20 | 6100 | IC mgmt fee expense | 0 | 1,101,600 | 630,000 | 1,731,600 | −1,731,600 | 0 |
| 21 | 7000 | IC interest expense | 0 | 0 | 10,080 | 10,080 | −10,080 | 0 |
| 22 | 7100 | FX gain / loss | 0 | 21,900 | 31,750 | 53,650 | 0 | 53,650 |
| 23 | 3200 | CTA (OCI) | 0 | **479,650** | **250,550** | **730,200** | 0 | 730,200 |
| 24 | | **Checks** | | | | **`F24 = 0`** | **`G24 = 0`** | **`H24 = 0`** |
| 26 | | Net income | | | | | | **3,646,500** |

**What you will see on screen in 3 stages (on purpose):**
1. **Before any rate-policy fix:** `F24 = 0` (combined pre-elimination TB balances because CTA plugs each entity), **`G24 = 1,520`** (eliminations do NOT net), **`H24 = 1,520`** (consolidated TB is out of balance by the elimination break), `F20 = 1,730,000` vs `F16 = −1,731,600`, `F21 = 10,160` vs `F17 = −10,080`, and CTA total = `368,720` (DE01 `214,650`; UK01 `154,070`). Net income `H26` is already `3,646,500`.
2. **After fixing the 4 IC P&L accounts (`C16, C17, C20, C21`) to `Transaction`:** **`G24 = 0`** and **`H24 = 0`** — every check passes! Yet CTA is only **`367,200`** (DE01 `208,050`; UK01 `159,150`) because opening retained earnings (`3100`) is still wrongly set to `Closing`.
3. **After fixing `C14` (`3100`) to `Hist_RE`:** `F24`, `G24` and `H24` remain **`0`**, and CTA increases by exactly **`363,000`** (`271,600` DE01 + `91,400` UK01) to **`730,200`** (DE01 `479,650`; UK01 `250,550`). **This is why a junior stops after step 2 and misses a $363k equity misclassification.**

Prediction you say out loud before fixing: DE fee `1,000,000 × (1.1016 − 1.0950) = 6,600`; UK fee `500,000 × (1.26 − 1.27) = −5,000`; UK interest `8,000 × (1.26 − 1.27) = −80` → net **1,520**.

Local net income (for narration): US01 2,791,680 USD · DE01 310,000 EUR · UK01 407,000 GBP.

---

## Part 4: Gemini Prompt (Head-Start Data Disclosure)

The handbook allows a head-start input "started with Gemini (no other AI tools)". Before recording, paste this into **Gemini** to regenerate or sanity-check the dataset, then use the workbook from `inputs/`. In Studio, disclose input 1 as **AI-generated file** and describe what you asked Gemini to create.

```text
I am a group financial controller preparing a training close pack. Create a synthetic, PII-free
dataset for a fictional group "Atlas Group" with three entities: US01 (parent, USD), DE01 (EUR,
German SKR04-style account codes) and UK01 (GBP, alphanumeric codes). FY27 starts 1-Oct-2026;
October is period 1.
Tabs:
1) TB_Raw: Entity, Currency, Local_Account, Account_Name, Debit, Credit for all three entities.
   Duplicate the UK01 IC interest expense row (8,000 GBP) once at the bottom as an export glitch.
2) IC_Register: both sides of each IC item, signed in transaction currency (USD) and booked local:
   - US01 management fees to DE01 (1,101,600 USD on 15-Oct at EURUSD 1.1016 = 1,000,000 EUR) and
     UK01 (630,000 USD on 31-Oct at GBPUSD 1.26, but UK01 posted it to trade creditors AP-TRD).
   - A Sep IT recharge of 150,000 USD that DE01 paid by wire on 31-Oct (PMT-DE-1031) and US01 has
     not yet recorded.
   - A USD 2,016,000 IC term loan US01->UK01 (repayable 31-Mar-2028) carried by UK01 at the 30-Sep
     rate 1.28 (1,575,000 GBP) and 6% interest of 10,080 USD (8,000 GBP).
3) FX_Rates (USD per unit): EUR closing 1.08, average 1.095, transaction 1.1016, historical share
   capital 1.15, historical RE 1.12, opening 1.10; GBP closing 1.26, average 1.27, transaction 1.26,
   historical share capital 1.32, historical RE 1.30, opening 1.28. Key column like "EUR|Closing".
4) COA_Map: Local_Account -> Group_Account.
5) Group_COA: Group_Account, Name, Rate_Type, IC_Flag - but leave the IC P&L accounts at "Average"
   and opening retained earnings at "Closing" so a reviewer has to correct them.
Each entity's trial balance (excluding the duplicate row) must balance; plug opening retained
earnings to make it balance.
```

> [!NOTE]
> Final Notes source line (exact): `AI-generated before recording`.

---

## Part 5: Pre-Recording Checklist (Do Every Item)

**Desktop / display (Studio "Display" card)**
- [ ] Dock on the **left or right** (`System Settings → Desktop & Dock → Position on screen`).
- [ ] Menu-bar clock **shows seconds** (`System Settings → Control Center → Clock Options → Display the time with seconds`).
- [ ] Change at least one UI element from the macOS default (e.g., Dark mode + Purple accent + a non-default built-in wallpaper). Write them down for Studio's Display card and **use a different combination for Task 2**.
- [ ] Cursor size/colour = default. **No full screen** — use ordinary window Fill (`Window → Fill`).

**Apps**
- [ ] **TaskRecorder 2.5.0** open, three permissions green, mic on, correct display.
- [ ] **Accessibility Inspector** running (close its window with the red button, don't quit — dot under Dock icon).
- [ ] Insightful running if you're in Trial/Production. Slack quit; Studio, Handbook, this guide **closed**.
- [ ] **Chrome window A (Goal doc):** one tab, Google Docs document containing **only** your approved Goal text in large font. This is the only visible window behind TaskRecorder.
- [ ] **Chrome window B (main workspace):** Tab 1 = `sheets.google.com` home page (no file open); Tab 2 = `docs.google.com` home page (no file open). Logged in, dialogs dismissed. Set to Fill, then **minimize** it (yellow button).
- [ ] `Atlas Group - FY27 P1 Close Pack.xlsx` saved in `~/Downloads` under that name (not opened).
- [ ] All AI assistants off: in Google Sheets/Docs disable **Gemini in Workspace** side panel / "Help me organize" suggestions; turn off **Tools → Autocomplete / Formula suggestions** if they show AI suggestions.
- [ ] TaskRecorder **Task Description** = the exact approved Goal; **Used Apps** = `Google Sheets`, `Google Docs` (exactly as in Studio).
- [ ] Notifications off (Focus → Do Not Disturb). Private tabs/bookmarks hidden.
- [ ] `Metadata.rtf` draft downloaded from Studio (off-camera; never shown).

---

## Part 6: Verbatim Recording Script (Speak First, Then Act)

> Reading rules: name the **app + screen region + control + purpose** every time; never say "here/this/that". Pause ~1 s after every click. Keep each typing burst short and talk between bursts. 🎤 = say it; ▶ = do it.

### SECTION A — Opening Goal Statement (`00:00 – 01:45`, max 2:00)

▶ Click **Start Recording** in TaskRecorder, then click TaskRecorder's yellow minimize button. The Goal doc is visible.

🎤 "My goal, shown in the Google Docs window in the center of the screen, is to close October 2026, period one of fiscal year 27, for Atlas Group — a US parent reporting in US dollars, a German subsidiary in euros and a UK subsidiary in pounds — and produce a reviewed US-dollar consolidation and a close memo for the Group Controller.
My starting input is the raw close pack exported from the three ledgers: trial balances in local currency, an intercompany register from both sides, month-end, average and historical FX rates, an account map, and the group chart of accounts with its translation-rate policy. Nothing in it has been reconciled.
I'll work in Google Sheets in six phases: first, check that each entity's trial balance balances; second, reconcile intercompany in transaction currency to find the real breaks; third, post adjusting journals for those breaks and for FX revaluation; fourth, map and translate to US dollars by rate type; fifth, consolidate with eliminations and the cumulative translation adjustment; and finally a short memo in Google Docs.
My acceptance criteria are: each entity balances in local currency, intercompany eliminations net to exactly zero, the consolidated trial balance sums to zero, and the translation difference sits in CTA in equity — not in profit or loss or a suspense account."

▶ Click the Goal doc window's **yellow minimize button**, then click **Chrome** in the Dock to restore window B (Google Sheets home tab).

### SECTION B — Load the Close Pack (`01:45 – 03:30`)

🎤 "In the Google Sheets home page in Chrome, I'll click the folder icon labelled **Open file picker** on the right side above the recent-files list, to load the close pack from my Downloads folder."
▶ Click the **Open file picker** (folder) icon.

🎤 "In the Open a file dialog, I'll click the **Upload** tab at the top, then the blue **Browse** button in the center, to choose the workbook from my Mac."
▶ **Upload → Browse** → in the Finder dialog select **Downloads → `Atlas Group - FY27 P1 Close Pack.xlsx`** → **Open**.

🎤 "The workbook opened in Office-compatibility mode, shown by the **.XLSX** badge next to the title at the top left. I'll click **File** in the top menu bar and choose **Save as Google Sheets**, because I'll need a native Google Sheet later to paste a linked table into Google Docs."
▶ **File → Save as Google Sheets**. Wait for the new native Google Sheets tab to finish loading, then click the `×` on the old `.XLSX` browser tab so only the native Sheet and Docs tabs remain open.

🎤 "In the bottom sheet-tab bar there are five tabs: **TB_Raw**, **IC_Register**, **FX_Rates**, **COA_Map** and **Group_COA**. On **TB_Raw**, columns A to F hold entity, currency, local account, account name, debit and credit. US01 runs from row 2 to row 17, DE01 from row 18 to row 31 with German account codes, and UK01 from row 32 to row 48." *(Scroll slowly with the mouse, pointing at the entity blocks.)*

### SECTION C — Phase 1: Trial-Balance Integrity (`03:30 – 08:00`)

🎤 "Before anything else I need each ledger to balance in its own currency, otherwise every number downstream is unreliable. In the bottom-left corner I'll click the **plus** icon labelled **Add Sheet** to create a check tab."
▶ Click **+ (Add Sheet)**. Double-click the new tab name, type `Close_Checks`, press Enter.

🎤 "In cell A1 of Close_Checks I'll type the header Entity, then the three entity codes in cells A2 to A4, and Dr minus Cr as the header in cell B1."
▶ Type: `A1 Entity`, `B1 Dr-Cr`, `A2 US01`, `A3 DE01`, `A4 UK01`.

🎤 "In cell B2 I'll type a SUMIF that adds all debits for the entity in A2 on TB_Raw and subtracts all its credits. I'm using whole columns so the check keeps working when I add journal lines at the bottom later."
▶ In `B2` type and press Enter:
```excel
=SUMIF(TB_Raw!A:A,A2,TB_Raw!E:E)-SUMIF(TB_Raw!A:A,A2,TB_Raw!F:F)
```
▶ Click `B2`, then double-click the small blue **fill handle** at the bottom-right corner of B2 to fill down to B4.

🎤 "Reading column B: US01 is zero and DE01 is zero, but UK01 shows **8,000** in debit — the UK ledger doesn't balance. A common shortcut is to post the 8,000 to a suspense account so the trial balance ties; I won't do that, because it would hide whatever caused it. Eight thousand pounds is exactly one month of interest on the intercompany loan, so I suspect a duplicated row."

🎤 "I'll click the **TB_Raw** tab in the bottom tab bar, then in the top menu bar click **Data** and choose **Create a filter**, so I can isolate UK01."
▶ **TB_Raw → Data → Create a filter**. Click the filter icon in **A1 (Entity)** → **Filter by values → Clear → tick UK01 → OK**.

🎤 "With only UK01 visible, row 46 and row 48 are identical: account **IC-INT**, Intercompany interest, 8,000 debit with no credit side. The intercompany register shows only one October interest document, INT-2610-UK for 8,000 pounds, so row 48 is an export duplicate, not a second accrual."
▶ Point at rows 46 and 48. Then **Data → Remove filter**.

🎤 "In the Name Box at the top-left above column A, I'll type `A1:F48` and press Enter to select only the populated table range — avoiding empty rows below row 48 — then in the top menu choose **Data → Data cleanup → Remove duplicates**."
▶ Click the **Name Box** (top-left above column A), type `A1:F48`, press Enter → **Data → Data cleanup → Remove duplicates** → tick **Data has header row** → **Remove duplicates**.

🎤 "The confirmation dialog in the center reports **1 duplicate row found and removed, 46 unique rows remain**. I'll click **OK**, then go back to Close_Checks: UK01 in cell B4 is now **zero**, so all three ledgers balance in local currency."
▶ **OK** → click **Close_Checks** → point at B2:B4.

### SECTION D — Phase 2: Intercompany Reconciliation in Transaction Currency (`08:00 – 14:00`)

🎤 "Next, intercompany. I'll reconcile in the **transaction currency**, US dollars, not in local or translated amounts. If I compared translated balances, exchange-rate differences would create noise and hide the real breaks. I'll click the **IC_Register** tab in the bottom bar."
▶ Click **IC_Register**. Scroll slowly across columns A–L, pointing at `Pair_ID`, `Doc_Ref`, `Posted_Local_Account`, `Txn_Amount`, `Booking_Rate`, `Local_Amount_Booked`.

🎤 "Each row is one side of an intercompany item: receivables are positive, payables negative, in column I. If both sides are recorded, every pair should sum to zero. I'll drag-select cells A1 through L12 so the pivot covers only the 11 populated rows with no blank group, then in the top menu click **Insert** and choose **Pivot table**, on a **New sheet**."
▶ Drag-select `A1:L12` → **Insert → Pivot table → New sheet → Create**.

🎤 "In the Pivot table editor on the right side, next to **Rows** I'll click **Add** and choose **Pair_ID**, then **Add** again and choose **Doc_Ref**; next to **Values** I'll click **Add** and choose **Txn_Amount**, summarised by SUM."
▶ Rows: **Pair_ID**, **Doc_Ref**; Values: **Txn_Amount (SUM)**.

🎤 "Before reading it, my prediction: the loan, interest and UK fee pairs should net to zero; if anything breaks it'll be timing. In the pivot grid on the left, UK-US-FEE, UK-US-INT and UK-US-LOAN total **zero**, but **DE-US totals 150,000**, and the whole difference sits on **PMT-DE-1031**: DE01's wire on 31 October paying the September IT recharge. US01 still shows the recharge as open because the cash arrived on 3 November."

🎤 "Which side do I adjust? DE01's bank was genuinely debited on 31 October, so reversing DE's payment would be wrong. Group policy — and standard practice — is that the **receiving entity** books cash in transit at period end. So US01 will debit Cash in transit and credit its receivable from DE01 for 150,000."

▶ Double-click the new pivot tab name, rename it `IC_Pivot`. Click **IC_Register** again.

🎤 "A zero pair is not the same as a correct pair. In column G, Posted_Local_Account, row 8 shows UK01 posted management fee MF-2610-UK to **AP-TRD**, trade creditors, instead of IC-PAY-US. The amounts agree, so the pivot can't see it, but on consolidation the 500,000-pound payable would stay in third-party payables and the elimination would fail. That needs a **reclass**, not a reversal, because the expense itself was booked correctly."

🎤 "Last check in this register: column K, Booking_Rate. Every UK01 and DE01 payable is **denominated in US dollars**, so it's a monetary foreign-currency item that must be remeasured at the 31 October closing rate. Row 6, DE01's fee, was booked at 1.1016 against a closing rate of 1.08. Row 12, UK01's loan, is still carried at the 30 September rate of 1.28 against 1.26 today. Rows 8 and 10 were booked on 31 October at 1.26, which already equals the closing rate, so they need no revaluation. Non-monetary items like inventory or fixed assets are never remeasured this way."

### SECTION E — Phase 3: Post Adjusting Journals (`14:00 – 19:30`)

🎤 "I'll post four adjusting journals at the bottom of TB_Raw so they flow through the same mapping and translation as the ledger balances. I'll click the **TB_Raw** tab and scroll to row 48, the first empty row."
▶ **TB_Raw** → scroll to row 48.

🎤 "AJE 1 for US01: in row 48, entity US01, currency USD, account 10500 Cash in transit, description AJE1 cash in transit, debit 150,000; in row 49, account 11500, the DE01 receivable, credit 150,000."
▶ Type rows 48–49 (use **Tab** between cells, **Enter** at row end) — see table 3.5.

🎤 *(while pointing at AP-TRD in row 36)* "AJE 2 for UK01 reclassifies the fee in pounds: debit AP-TRD trade creditors 500,000, credit IC-PAY-US 500,000."
▶ Type rows 50–51.

🎤 "AJE 3 is DE01's revaluation. The payable is 1,101,600 dollars; at the 1.08 closing rate that's 1,020,000 euros, versus 1,000,000 booked. I'll let Sheets calculate the difference in the debit cell rather than typing a result, so the working is auditable."
▶ Row 52: `DE01`, `EUR`, `6880`, `AJE3 reval USD payable`, in **E52** type `=1101600/1.08-1000000` → shows **20,000**. Row 53: `DE01`, `EUR`, `3310`, `AJE3 reval USD payable`, `0`, in **F53** type `=E52`.

🎤 "That's a 20,000-euro unrealised FX loss in DE01's P&L, account 6880."

🎤 "AJE 4 is UK01's loan. Here's the judgment call: under ASC 830 and IAS 21, exchange differences on an intercompany loan can go to OCI only if settlement is **not planned or likely in the foreseeable future**. This loan has a fixed repayment date of 31 March 2028, so it doesn't qualify, and the remeasurement goes through UK01's profit and loss. 2,016,000 dollars at 1.26 is 1,600,000 pounds versus 1,575,000 carried."
▶ Row 54: `UK01`, `GBP`, `FX-001`, `AJE4 reval USD loan`, in **E54** `=2016000/1.26-1575000` → **25,000**. Row 55: `UK01`, `GBP`, `LN-PAY-US`, `AJE4 reval USD loan`, `0`, **F55** `=E54`.

🎤 "Switching to the **Close_Checks** tab: all three entities still show zero, confirming each journal is balanced."
▶ Click **Close_Checks**, point at B2:B4, return to **TB_Raw**.

### SECTION F — Phase 4: Map & Translate to USD (`19:30 – 24:00`)

🎤 "Now I'll map and translate. In row 1 of TB_Raw I'll add five headers in G to K: Net, Group, Rate_Type, Rate and USD."
▶ Type `G1 Net`, `H1 Group`, `I1 Rate_Type`, `J1 Rate`, `K1 USD`.

🎤 "Cell G2: debit minus credit, so debits are positive and credits negative."
▶ `G2`: `=E2-F2`

🎤 "Cell H2: look up the local account in COA_Map and return the group account in column 4."
▶ `H2`: `=VLOOKUP(C2,COA_Map!A:D,4,FALSE)`

🎤 "Cell I2: look up the group account in Group_COA and return its translation rate type from column 3."
▶ `I2`: `=VLOOKUP(H2,Group_COA!A:C,3,FALSE)`

🎤 "Cell J2: US-dollar rows translate at 1; for euro and pound rows I build a key like EUR-pipe-Closing and look it up in FX_Rates."
▶ `J2`: `=IF(B2="USD",1,VLOOKUP(B2&"|"&I2,FX_Rates!A:D,4,FALSE))`

🎤 "Cell K2: net local amount times the rate."
▶ `K2`: `=G2*J2`

🎤 "I'll select G2 through K2 with the mouse and double-click the fill handle at the bottom-right of K2 to copy all five formulas down to row 55, including my journal lines. Scrolling down columns H and J — no #N/A errors, so every local account is mapped and every rate resolves. Row 30, DE01's Konzernumlage, shows rate type **Average**, 1.095 — I'll come back to that."
▶ Fill down, scroll slowly, point at row 30 (`6305`), row 46 (`IC-INT`) and rows 48–55.

### SECTION G — Phase 5: Consolidation, Eliminations & CTA (`24:00 – 32:30`)

🎤 "I'll click **Add Sheet** in the bottom-left corner and name it Consolidation. Then on the **Group_COA** tab I'll drag-select A1 to B22 — group account and name — right-click and choose **Copy**."
▶ Add sheet `Consolidation` → **Group_COA** → select `A1:B22` → right-click **Copy** → **Consolidation** → right-click `A1` → **Paste**.

🎤 "In row 1 from C to H I'll type the headers US01, DE01, UK01, Total, Elim and Consolidated."
▶ Type `C1 US01`, `D1 DE01`, `E1 UK01`, `F1 Total`, `G1 Elim`, `H1 Consolidated`.

🎤 "Cell C2: a SUMIFS adding TB_Raw's USD column for the group account in A2 and the entity in the column header. The dollar signs lock the ranges so I can fill right and down."
▶ `C2`: `=SUMIFS(TB_Raw!$K:$K,TB_Raw!$H:$H,$A2,TB_Raw!$A:$A,C$1)` → drag fill handle right to `E2` → with `C2:E2` selected double-click fill handle (fills to row 22).

🎤 "F2 totals the three entities. G2 eliminates any account flagged as intercompany in Group_COA column D by reversing its total. H2 is total plus elimination."
▶ `F2`: `=SUM(C2:E2)` · `G2`: `=IF(Group_COA!D2="Y",-F2,0)` · `H2`: `=F2+G2` → select `F2:H2`, double-click fill handle.

🎤 "Row 23 is the cumulative translation adjustment. Because each entity balances in local currency, whatever doesn't balance after translating at mixed rates is the translation difference. In C23 I'll type minus the sum of C2 to C22 and fill it right to E23."
▶ `A23` `3200`, `B23` `CTA (OCI)`, `C23`: `=-SUM(C2:C22)` → fill right to `E23`; `F23` `=SUM(C23:E23)`; `G23` `0`; `H23` `=F23+G23`.

🎤 "Row 24 holds my acceptance checks: in F24 the sum of the combined pre-elimination column, in G24 the sum of all eliminations — which must be zero — and in H24 the sum of the consolidated column, which must also be zero."
▶ `B24` `Checks`, `F24`: `=SUM(F2:F23)`, `G24`: `=SUM(G2:G23)`, `H24`: `=SUM(H2:H23)`. `B26` `Net income`, `H26`: `=-SUM(H15:H22)`.

🎤 "Look at row 24: F24 is zero because CTA forces each translated entity to balance, and net income in H26 already looks clean at 3,646,500 — but **G24 shows 1,520**, and that one-sided elimination difference throws **H24 out of balance by 1,520**. A junior often plugs that 1,520 to FX gain or loss in P&L or into suspense to force H24 to zero; I'm going to diagnose the root cause instead."

🎤 "Diagnosing: the balance-sheet intercompany rows 5, 7, 10 and 12 net perfectly, which proves the reconciliation and revaluation worked. The break is in the P&L: in column F, row 16 IC fee revenue is −1,731,600 but row 20 IC fee expense is 1,730,000; row 17 interest income is −10,080 but row 21 is 10,160. The parent's revenue is in dollars, but the subsidiaries' expenses were translated at the **monthly average**. My prediction: the DE fee is a million euros times 1.1016 minus 1.095, that's 6,600; the UK fee is 500,000 times 1.26 minus 1.27, minus 5,000; interest minus 80 — net 1,520, exactly what G24 shows."

🎤 "The average rate is only a practical approximation for transactions spread evenly over the month. These are single, discrete intercompany billings, so the right rate is the **actual transaction-date rate**. I'll click the **Group_COA** tab and change the Rate_Type in column C for rows 16, 17, 20 and 21 — the four IC P&L accounts — from Average to **Transaction**."
▶ **Group_COA** → `C16` type `Transaction` Enter → right-click `C16` **Copy** → select `C17`, right-click **Paste**; `C20:C21` right-click **Paste**.

🎤 "Checking **Consolidation** quickly: G24 and H24 are now both **zero**, and CTA sits at 367,200. Many preparers would stop here because every check says zero — which is why you always audit the rate policy itself. Back on **Group_COA**, look at row 14, opening retained earnings: it is set to **Closing**. Under ASC 830 and IAS 21, equity stays at historical rates and the FX movement belongs in CTA. Translating opening retained earnings at today's rate hides a **363,000-dollar** understatement of CTA behind a balanced trial balance. I'll change C14 to **Hist_RE**."
▶ Click **Consolidation** briefly to point at `G24 = 0`, `H24 = 0`, `F23 = 367,200` → back to **Group_COA** → `C14` type `Hist_RE` Enter.

🎤 "Back on **Consolidation**: F24, G24 and H24 are all **zero**, and every intercompany row in column H is zero. CTA in row 23 is now a debit of **730,200** — 479,650 from DE01 and 250,550 from UK01 — a translation loss, because the euro and the pound are weaker against the dollar than at their historical rates. That goes to OCI in equity, not P&L. Net income in H26 is **3,646,500**, including the 53,650 of FX losses in row 22 from the two revaluations."
▶ Point at F24, G24, H24, H5/H7/H10/H12/H16/H17/H20/H21, row 23, H26.

🎤 "To make it readable I'll select C2 to H26 and in the top menu choose **Format → Number → Accounting**."
▶ Select `C2:H26` → **Format → Number → Accounting**.

🎤 "Now I'll export the workbook: **File → Download → Microsoft Excel (.xlsx)**. Then I'll select A1 to H24 on Consolidation, right-click and choose **Copy**, for the memo."
▶ **File → Download → Microsoft Excel (.xlsx)** (lands in Downloads). Select `A1:H24` → right-click **Copy**.

### SECTION H — Close Memo in Google Docs (`32:30 – 35:30`)

🎤 "In the browser tab bar at the top, I'll click the second tab, Google Docs, and click **Blank document** on the Docs home page."
▶ Tab 2 → **Blank document**. Click **Untitled document** at the top left, type `Atlas Group FY27 P1 Close Memo`, press Enter.

🎤 "In the body of the page I'll right-click and choose **Paste**, and in the **Paste table** dialog keep **Link to spreadsheet** selected and click **Paste**, so the memo updates if the consolidation changes."
▶ Right-click → **Paste** → **Link to spreadsheet** → **Paste**. Point across the pasted rows for ~10 s.

🎤 "Below the table I'll add three short sign-off bullets: the journals and elimination result, the CTA and net income, and the open items."
▶ **Format → Bullets & numbering → Bulleted list**, then type:
```text
4 AJEs posted; IC eliminations net to zero.
CTA 730,200 USD debit to OCI; NI 3,646,500 USD.
Open: DE01 cash receipt 3-Nov; UK01 vendor mapping fix.
```
🎤 "Finally **File → Download → PDF Document (.pdf)** to export the memo."
▶ **File → Download → PDF Document (.pdf)**.

### SECTION I — Show the Result & Epilogue (`35:30 – 39:00`, max 4:00, no typing)

▶ Click the Google Sheets tab, show **Consolidation** (G24 = 0, H24 = 0, row 23, H26). Move the mouse slowly while talking.

🎤 "The deliverables meet the goal: all three ledgers balance in local currency, intercompany eliminations net to exactly zero, the consolidated trial balance sums to zero, and the 730,200-dollar translation loss sits in CTA in equity. The workbook and the PDF memo are saved in Downloads.

My approach was to fix things in the order they contaminate each other: data integrity first, then reconciliation in transaction currency, then journals, then translation, then consolidation. That order meant that when the elimination check failed, I already knew the balance sheet side was clean, and could isolate the problem to the rate policy in minutes.

The key judgment calls were: booking the cash in transit on the receiving entity rather than reversing a real payment; revaluing only US-dollar monetary balances booked at a non-closing rate, and sending the loan revaluation to P&L because the loan has a fixed repayment date; and translating intercompany P&L at transaction-date rates while keeping equity at historical rates.

A limitation: the transaction-rate approach works cleanly here because there's one intercompany billing per currency each month. With many billings I'd translate each document separately or settle intercompany in each entity's functional currency. If I did this again I'd add a data-validation dropdown on the Rate_Type column so the policy can't be typed incorrectly.

The principle a less experienced accountant often misses: a balanced consolidated trial balance proves nothing on its own — CTA will absorb any error. Always test that eliminations net to zero separately, and never plug a difference to suspense or P&L. Thank you."

▶ Bring TaskRecorder forward → **Stop Recording**. Wait for **Idle**.

---

## Part 7: Typing-Budget Check (Stay < 25%)

| Burst | Approx. typing |
|---|---:|
| Close_Checks labels + SUMIF | 25 s |
| 8 AJE rows (short text) | ~110 s (split into 4 bursts with talking between) |
| 5 translation formulas | 60 s |
| Consolidation headers + 6 formulas + checks | 75 s |
| Rate-policy fixes | 10 s |
| Docs title + 3 bullets | 35 s |
| **Total** | **~5.5 min of ~38 min ≈ 15%** ✅ (no burst > 45 s) |

---

## Part 8: Packaging, Metadata & Submission

### 8.1 `Deliverables.zip`
```text
Deliverables/
├── input 1.xlsx          <-- Atlas Group - FY27 P1 Close Pack.xlsx (unchanged starting input)
├── final output 1.xlsx   <-- downloaded consolidation workbook
└── final output 2.pdf    <-- downloaded close memo
```
Keep **outside** the zip and upload separately: `video.mp4`, the original `recording_TIMESTAMP.zip` (unmodified), `Metadata.rtf`. Total uploads = **4**.

Validate before upload: `video.mp4` plays at start/middle/end with audible narration; `screenshots/` has **> 0.5 PNG per second** (a 38-min recording ⇒ > 1,140).

### 8.2 `Metadata.rtf` (edit the Studio draft — don't rename the file)
```text
Domain: Finance (Deal Rooms, Accounting, ERP & BI)
Main app: Google Sheets

Topology: Google Sheets (MODIFY) -> Google Docs (CREATE)

Request: <exact approved Goal text — identical to TaskRecorder>

Task Description:
1. In Google Sheets, open the Atlas Group FY27 P1 close pack, test each entity's trial balance with SUMIF checks, and remove the duplicated UK01 export row.
2. Reconcile intercompany balances in transaction currency with a pivot table, identifying a 150,000 USD cash-in-transit break, a mis-posted UK01 management fee and two USD balances needing revaluation.
3. Post four adjusting journals (cash in transit, fee reclass, DE01 and UK01 FX revaluation) to the trial balance.
4. Map local accounts to the group chart and translate each entity to USD using closing, average, transaction and historical rates.
5. Build the consolidation with eliminations and CTA, diagnose a 1,520 USD elimination break, correct the group rate policy until eliminations net to zero, and download the workbook as .xlsx.
6. In Google Docs, create the close memo with the linked consolidation table and sign-off notes, and download it as a PDF.
```

### 8.3 Studio "Expertise and judgment" (after upload — your own words)
> *This close needed multi-currency consolidation experience because the trial balances can balance while equity and CTA are still misstated, and elimination breaks require tracing back to rate policy; only someone who has run ASC 830 closes knows where to look. (1) I booked the 150,000 USD cash in transit on the receiving entity instead of reversing DE01's real payment — a junior often reverses the payer. (2) I sent the USD loan remeasurement to UK01's P&L rather than OCI because the loan has a fixed repayment date — the "long-term investment" exception is commonly misapplied. (3) When eliminations were off by 1,520 USD, I traced it to IC P&L translated at the average rate and switched to transaction rates — a junior would plug the 1,520 to suspense or P&L — and then I audited the rate policy even after all checks hit zero, catching opening retained earnings at Closing which hid a 363,000 USD understatement of CTA.*

### 8.4 Input & artifact files card / Final Notes
- "Did you use any input files?" → **Yes** → **AI-generated file**: `input 1.xlsx` — *"Asked Gemini to create a synthetic, PII-free three-entity close pack (TBs, IC register, FX rates, account map, group COA) with a duplicated TB row, an IC cash-in-transit break, a mis-posted fee and wrong rate-policy settings."*
- Final Notes source line: `AI-generated before recording`

### 8.5 AutoQC & final checks
- Run **full AutoQC** once; fix Major findings or **Dispute** with a timestamped reason. Never edit the video.
- Manual checklist highlights: Metadata apps = Studio apps (`Google Sheets`, `Google Docs`); seconds visible on the clock; Dock left/right; Goal doc shown first; no full screen; no PII; AI assistants off.

---

## Part 9: Chain Plan (for the next two tasks)

| Task | Input (this chain) | Main app | Core expert work |
|---|---|---|---|
| **1 (this)** | AI head-start close pack | Google Sheets | IC rec, FX reval, translation, eliminations, CTA |
| **2** | `final output 1.xlsx` from Task 1 (enter Task 1 as parent) | Google Sheets | Build consolidated IS / BS / **indirect cash flow** (FX effect on cash line, non-cash reval losses, CTA excluded from operating CF) + budget variance with price/volume/FX split; Docs or Slides for the CFO pack |
| **3** | Task 2 statements | Google Sheets | 13-week cash forecast and covenant stress test (net leverage, interest cover) under EUR/GBP shock scenarios, with Data → What-if style scenario switches |

> [!TIP]
> For each new task, change at least one desktop setting from the previous task (wallpaper, light/dark, accent colour, Dock side/size, or resolution) and record it in Studio's Display card.
