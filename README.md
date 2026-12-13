# BOTECHKA

## Supabase database setup

Run [`src/schema/botechka_complete.sql`](./src/schema/botechka_complete.sql) in the Supabase SQL Editor, then run [`src/schema/beneficiary_budget.sql`](./src/schema/beneficiary_budget.sql) to migrate annual medicine budgets onto beneficiary records and enable atomic budget enforcement. The scripts expect Supabase's standard `auth` and `storage` schemas.
Run [`src/schema/botechka_complete.sql`](./src/schema/botechka_complete.sql) in the Supabase SQL Editor. It combines the required schema, access policies, database functions, storage buckets, audit trail, annual beneficiary benefits, and backup/recovery setup in dependency order. Then run [`src/schema/beneficiary_account_sync.sql`](./src/schema/beneficiary_account_sync.sql) to add beneficiary-account linking, profile completion policies, missing-record recovery, and legacy-account backfill. These scripts expect Supabase's standard `auth` and `storage` schemas.
After the complete schema, run [`src/schema/medicine_disposals.sql`](./src/schema/medicine_disposals.sql) to enable audited batch disposal and enforce batch-level expiration checks during dispensing. Run it before using the updated Inventory module.

The script is safe to rerun for its supported schema changes. Take a database backup before applying it to an existing deployment and review any SQL Editor errors before using the updated application.

The public homepage calls `get_beneficiary_count()` without requiring a session. That function exposes only the count of non-archived beneficiaries—not their personal data—and is executable by the `anon` and `authenticated` roles. Run the updated schema script in Supabase to apply this permission change to an existing project.

## Account management function

Deploy the included account-management Edge Function so Admin and Super Admin account creation and role updates can use the server-side Auth Admin API:

```powershell
supabase link --project-ref YOUR_PROJECT_REF
supabase functions deploy manage-accounts
```

The function uses the Supabase URL, anon key, and service-role key from the Edge Function environment. Keep the service-role key server-side; never add it to the Vue app.

## Inventory workbook upload

Batch Upload accepts `.xlsx` workbooks. Use the first worksheet with these required columns:

`medicine_name`, `category`, `quantity`, `dosage`, `unit`, `batch_number`, `supplier`, `manufacturing_date`, `expiration_date`

Optional columns are `brand_name`, `medicine_id`, `price` (or `price_per_unit`), and `restock_level`. Enter dates as Excel date cells or `YYYY-MM-DD`. Each valid row is saved as a medicine and stock batch; if a later row fails, the error reports how many earlier rows were saved.

## Annual beneficiary medicine limit

Each linked beneficiary account has a ₱20,000 limit per calendar year in the Asia/Manila timezone. Creating, approving, or preparing a medicine request does not reduce the available budget; medicine cost is counted only after a successful dispensing transaction. Verified returns and voided transactions restore the corresponding amount.

## Backups

Backup restore merges records and does not delete records absent from a backup. Backups do not include Supabase Auth credentials or uploaded images and prescriptions.
