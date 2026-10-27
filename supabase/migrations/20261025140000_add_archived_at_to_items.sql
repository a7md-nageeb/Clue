-- Adds archive timestamp so archived notes sync across devices.
-- Apply in Supabase Dashboard → SQL Editor, or via: supabase db push

ALTER TABLE public.items
ADD COLUMN IF NOT EXISTS archived_at timestamptz;

ALTER TABLE public.items
ADD COLUMN IF NOT EXISTS show_archived_in_menu_bar boolean NOT NULL DEFAULT false;
