# Campus relationship migration

This migration adds nullable bigint/uuid link columns and foreign keys to the existing
Campus database tables. It is intentionally non-destructive and does not populate or guess
relationships for existing rows.

Before applying:

1. Back up the Supabase database.
2. Run the migration in Supabase SQL Editor or a reviewed migration workflow.
3. Check that all existing table names match, including `school`, `school_membership`,
   `fee_invoice`, `assessment results`, and `inventory items`.
4. The migration does not enable or replace RLS policies.
5. Existing rows should be assigned relationship values through reviewed data-import
   scripts before enforcing stricter constraints.

After applying, verify:

```sql
select tc.table_name, kcu.column_name, ccu.table_name as referenced_table,
       ccu.column_name as referenced_column
from information_schema.table_constraints tc
join information_schema.key_column_usage kcu
  on tc.constraint_name = kcu.constraint_name
join information_schema.constraint_column_usage ccu
  on ccu.constraint_name = tc.constraint_name
where tc.constraint_type = 'FOREIGN KEY'
  and tc.table_schema = 'public'
order by tc.table_name, kcu.column_name;
```
