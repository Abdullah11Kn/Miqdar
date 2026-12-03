-- A signed-in person deletes their own Miqdar account (Apple requires this inside any app with sign-in).
-- Their scale claim goes with it (scale_claims.user_id cascades). The diary lives on the phone,
-- not here, so the app's own Delete All My Data stays separate.
create function public.delete_my_account()
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  delete from auth.users where id = auth.uid();
end;
$$;

revoke execute on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
