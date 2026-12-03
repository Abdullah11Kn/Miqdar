-- Gemini through the server (issue #45, ticket #50). The app sends its request to the Edge Function
-- `gemini`, which holds the key. Each forwarded request takes one from a daily allowance per person
-- (anonymous phone or Apple account) and one from a daily total for the whole project, so a lost or
-- misused phone cannot run up the bill. Days are UTC.

create table public.gemini_usage (
  day date not null,
  user_id uuid not null references auth.users (id) on delete cascade,
  requests integer not null default 0,
  primary key (day, user_id)
);

alter table public.gemini_usage enable row level security;
-- No policies: only the Edge Function, with the service role, reads and writes it.

-- Takes one request from today's allowance. Answers 'ok', 'user_limit' or 'total_limit'; a refused
-- request is not counted. The row lock on the person's row keeps two requests from both slipping in.
create function public.gemini_take(p_user uuid, p_per_user integer, p_total integer)
returns text
language plpgsql security definer set search_path = ''
as $$
declare
  v_today date := (now() at time zone 'utc')::date;
  v_mine integer;
  v_all integer;
begin
  insert into public.gemini_usage as u (day, user_id, requests) values (v_today, p_user, 0)
  on conflict (day, user_id) do nothing;
  select requests into v_mine from public.gemini_usage where day = v_today and user_id = p_user for update;
  if v_mine >= p_per_user then
    return 'user_limit';
  end if;
  select coalesce(sum(requests), 0) into v_all from public.gemini_usage where day = v_today;
  if v_all >= p_total then
    return 'total_limit';
  end if;
  update public.gemini_usage set requests = requests + 1 where day = v_today and user_id = p_user;
  return 'ok';
end;
$$;

revoke execute on function public.gemini_take(uuid, integer, integer) from public, anon, authenticated;
grant execute on function public.gemini_take(uuid, integer, integer) to service_role;
grant select, insert, update, delete on table public.gemini_usage to service_role;
