# my-MiXCOM-fintech-Finance-management-futter-code

Dedicated Flutter application for **MiXCOM Fintech** financial oversight:
- **P&L Overview:** Net profit/loss, gross fee/margin, commissions, and gateway costs.
- **Role-Based Transactions:** Filter and inspect transactions across `DISTRIBUTOR`, `AGENT`, and `CUSTOMER` with detailed receipts.
- **Commissions & Settlements:** Track pending vs settled commissions and mark settlements complete.
- **Ledger Entries:** Record manual finance/reconciliation entries to Supabase (`finance_ledger` with `customer_txns` fallback).

## Project Structure
- `lib/main.dart` — Complete Finance & P&L UI, state, and Supabase REST integration
- `pubspec.yaml` — Flutter dependencies (`http`)
- `.github/workflows/finance-build.yml` — Automated Web and APK build workflow
