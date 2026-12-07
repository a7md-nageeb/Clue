-- Clue sync uses ordinary row operations authenticated as the note owner.
revoke all privileges on table public.items from public, anon, authenticated;
grant select, insert, update, delete on table public.items to authenticated;
grant all privileges on table public.items to service_role;

drop policy if exists "Users can select their own items" on public.items;
drop policy if exists "Users can view their own items" on public.items;
drop policy if exists "Users can insert their own items" on public.items;
drop policy if exists "Users can update their own items" on public.items;
drop policy if exists "Users can delete their own items" on public.items;

create policy "Users can select their own items"
  on public.items for select to authenticated
  using ((select auth.uid()) = user_id);

create policy "Users can insert their own items"
  on public.items for insert to authenticated
  with check ((select auth.uid()) = user_id);

create policy "Users can update their own items"
  on public.items for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy "Users can delete their own items"
  on public.items for delete to authenticated
  using ((select auth.uid()) = user_id);
