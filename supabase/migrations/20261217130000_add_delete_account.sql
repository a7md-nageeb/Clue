-- Lets a signed-in user delete their own account from the app. Notes and
-- settings go with it (both tables cascade from auth.users), as do the
-- account's sessions and sign-in identities. It takes no arguments, so a
-- caller can only ever delete themselves. Calling it again after a lost
-- response does nothing and succeeds.
create function public.delete_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  caller_id uuid := auth.uid();
begin
  if caller_id is null then
    raise exception 'Sign in to delete your account' using errcode = '42501';
  end if;
  delete from auth.users where id = caller_id;
end;
$$;

revoke all privileges on function public.delete_account() from public, anon, authenticated;
grant execute on function public.delete_account() to authenticated;
