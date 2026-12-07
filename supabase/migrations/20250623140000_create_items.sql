-- Baseline for the items table that was originally created in the dashboard.
-- Keep the existing production table and rows when adopting migrations.
create table if not exists public.items (
  id uuid primary key,
  user_id uuid references auth.users (id) on delete cascade,
  title text not null,
  content text not null,
  icon text,
  is_pinned boolean not null default false,
  created_at timestamptz not null default timezone('utc'::text, now()),
  updated_at timestamptz not null default timezone('utc'::text, now()),
  deleted_at timestamptz
);

alter table public.items enable row level security;
