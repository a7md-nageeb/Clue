-- Which migrations are live, judged by what each one leaves behind. Read-only.
-- clients_can_write must be false once 20261122150000 is live. policies lists
-- every rule on items: anything beyond the four "their own items" ones needs
-- a look, because the cleanup only drops policies it knows by name.
with col as (
  select column_name from information_schema.columns
  where table_schema = 'public' and table_name = 'items'
), con as (
  select conname from pg_constraint
  where conrelid = to_regclass('public.items')
), checks (version, deployed) as (
  values
    ('20250623140000', to_regclass('public.items') is not null),
    ('20250623143000', exists (select from col where column_name = 'show_in_menu_bar')),
    ('20261025140000', (select count(*) = 2 from col where column_name in ('archived_at', 'show_archived_in_menu_bar'))),
    ('20261122140000', not has_table_privilege('anon', 'public.items', 'select, insert, update, delete')
      and (select count(*) = 4 and bool_and(roles = '{authenticated}') from pg_policies
           where schemaname = 'public' and tablename = 'items')),
    ('20261122150000', to_regprocedure('public.sync_item(jsonb, bigint)') is not null
      and exists (select from col where column_name = 'revision')),
    ('20261122160000', exists (select from col where column_name = 'sync_cursor')),
    ('20261122170000', exists (select from con where conname = 'items_deleted_metadata_only')),
    ('20261205120000', exists (select from col where column_name = 'icon_color')
      and exists (select from con where conname = 'items_icon_color_known')),
    ('20261208120000', to_regclass('public.user_settings') is not null
      and to_regprocedure('public.save_home_chip_order(text[], bigint)') is not null),
    ('20261217120000', case when to_regclass('public.user_settings') is null then false
      else not has_table_privilege('anon', to_regclass('public.user_settings'), 'select, insert, update, delete') end),
    ('20261217130000', to_regprocedure('public.delete_account()') is not null),
    ('20261217140000', coalesce((select prosrc like '%others_cursor%' from pg_proc
      where oid = to_regprocedure('public.sync_item(jsonb, bigint)')), false))
)
select version, deployed,
  has_table_privilege('authenticated', 'public.items', 'insert, update, delete') as clients_can_write,
  (select string_agg(policyname || ' ' || cmd || ' ' || roles::text, '; ' order by policyname)
   from pg_policies where schemaname = 'public' and tablename = 'items') as policies
from checks order by version;
