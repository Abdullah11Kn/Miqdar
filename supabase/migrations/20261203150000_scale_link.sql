-- Miqdar: a phone reaches the scale through Supabase (issue #45, ticket #46).
--
-- A scale signs in as its own Supabase user (scales.device_user). A phone signs in anonymously and
-- claims a scale with the code from the QR on the scale's touchscreen. One phone holds a scale at a
-- time. Every claim gets a new random session, and the scale's Realtime channel is named after it:
-- scale:<scale_id>:<session>. Realtime checks access only when a phone joins a channel, so a phone
-- that lost the scale to a newer claim is left on a channel the scale no longer listens to.
-- Photos live under <scale_id>/<session>/ in the private bucket scale-photos, readable only by the
-- phone holding that session. Tables are reached only through the functions below.

create table public.scales (
  id text primary key check (id ~ '^[a-z0-9-]{3,40}$'),
  device_user uuid not null unique references auth.users (id) on delete cascade,
  name text not null default 'Miqdar scale',
  pair_code text,
  pair_code_expires timestamptz,
  created_at timestamptz not null default now()
);

create table public.scale_claims (
  scale_id text primary key references public.scales (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  session text not null,
  claimed_at timestamptz not null default now()
);

alter table public.scales enable row level security;
alter table public.scale_claims enable row level security;
-- No policies: nobody reads or writes these tables directly, only through the functions.

-- The scale, signed in as its device user: a fresh single-use code for its QR, valid 10 minutes.
create function public.scale_new_pair_code(p_scale_id text)
returns table (code text, expires_at timestamptz)
language plpgsql security definer set search_path = ''
as $$
declare
  v_code text := substr(replace(gen_random_uuid()::text, '-', ''), 1, 10);
  v_expires timestamptz := now() + interval '10 minutes';
begin
  update public.scales s
     set pair_code = v_code, pair_code_expires = v_expires
   where s.id = p_scale_id and s.device_user = auth.uid();
  if not found then
    raise exception 'not this scale' using errcode = '42501';
  end if;
  return query select v_code, v_expires;
end;
$$;

-- A phone claims a scale with the code from its QR. A newer claim replaces an older one.
create function public.scale_claim(p_scale_id text, p_code text)
returns table (scale_id text, name text, session text)
language plpgsql security definer set search_path = ''
as $$
declare
  v_name text;
  v_session text := replace(gen_random_uuid()::text, '-', '');
begin
  if auth.uid() is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  update public.scales s
     set pair_code = null, pair_code_expires = null
   where s.id = p_scale_id
     and s.pair_code is not null
     and s.pair_code = p_code
     and s.pair_code_expires > now()
  returning s.name into v_name;
  if v_name is null then
    raise exception 'code not valid' using errcode = 'P0001', hint = 'PAIR_CODE_INVALID';
  end if;
  insert into public.scale_claims as c (scale_id, user_id, session, claimed_at)
  values (p_scale_id, auth.uid(), v_session, now())
  on conflict on constraint scale_claims_pkey
  do update set user_id = excluded.user_id, session = excluded.session, claimed_at = excluded.claimed_at;
  return query select p_scale_id, v_name, v_session;
end;
$$;

-- The phone holding a scale, or the scale itself, ends the claim.
create function public.scale_release(p_scale_id text)
returns void
language sql security definer set search_path = ''
as $$
  delete from public.scale_claims c
   where c.scale_id = p_scale_id
     and (c.user_id = auth.uid()
          or exists (select 1 from public.scales s where s.id = c.scale_id and s.device_user = auth.uid()));
$$;

-- The scale asks who holds it now. No row means no phone.
create function public.scale_current_claim(p_scale_id text)
returns table (session text, user_id uuid, claimed_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select c.session, c.user_id, c.claimed_at
    from public.scale_claims c
    join public.scales s on s.id = c.scale_id
   where c.scale_id = p_scale_id and s.device_user = auth.uid();
$$;

-- A phone asks which scale it holds, for example after a restart. No row means none.
create function public.scale_my_claim()
returns table (scale_id text, name text, session text)
language sql stable security definer set search_path = ''
as $$
  select c.scale_id, s.name, c.session
    from public.scale_claims c
    join public.scales s on s.id = c.scale_id
   where c.user_id = auth.uid();
$$;

-- Access checks used by the Realtime and Storage policies.
-- p_scale_id/p_session belong to the current claim, and the caller holds it or is the scale.
create function public.scale_session_allowed(p_scale_id text, p_session text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1
      from public.scale_claims c
      join public.scales s on s.id = c.scale_id
     where c.scale_id = p_scale_id
       and c.session = p_session
       and (c.user_id = auth.uid() or s.device_user = auth.uid())
  );
$$;

create function public.scale_is_device(p_scale_id text)
returns boolean
language sql stable security definer set search_path = ''
as $$
  select exists (select 1 from public.scales s where s.id = p_scale_id and s.device_user = auth.uid());
$$;

revoke execute on function
  public.scale_new_pair_code(text), public.scale_claim(text, text), public.scale_release(text),
  public.scale_current_claim(text), public.scale_my_claim(),
  public.scale_session_allowed(text, text), public.scale_is_device(text)
  from public, anon;
grant execute on function
  public.scale_new_pair_code(text), public.scale_claim(text, text), public.scale_release(text),
  public.scale_current_claim(text), public.scale_my_claim(),
  public.scale_session_allowed(text, text), public.scale_is_device(text)
  to authenticated;

-- Realtime: private channels named scale:<scale_id>:<session>, for broadcast only.
create policy "scale channel: receive"
  on realtime.messages for select to authenticated
  using (
    realtime.messages.extension = 'broadcast'
    and split_part((select realtime.topic()), ':', 1) = 'scale'
    and public.scale_session_allowed(
          split_part((select realtime.topic()), ':', 2),
          split_part((select realtime.topic()), ':', 3))
  );

create policy "scale channel: send"
  on realtime.messages for insert to authenticated
  with check (
    realtime.messages.extension = 'broadcast'
    and split_part((select realtime.topic()), ':', 1) = 'scale'
    and public.scale_session_allowed(
          split_part((select realtime.topic()), ':', 2),
          split_part((select realtime.topic()), ':', 3))
  );

-- Storage: scale-photos/<scale_id>/<session>/<file>.jpg. The scale writes; the holding phone reads.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('scale-photos', 'scale-photos', false, 5242880, array['image/jpeg'])
on conflict (id) do nothing;

create policy "scale photos: holder and scale read"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'scale-photos'
    and public.scale_session_allowed((storage.foldername(name))[1], (storage.foldername(name))[2])
  );

create policy "scale photos: scale lists its own"
  on storage.objects for select to authenticated
  using (bucket_id = 'scale-photos' and public.scale_is_device((storage.foldername(name))[1]));

create policy "scale photos: scale writes"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'scale-photos' and public.scale_is_device((storage.foldername(name))[1]));

create policy "scale photos: scale replaces"
  on storage.objects for update to authenticated
  using (bucket_id = 'scale-photos' and public.scale_is_device((storage.foldername(name))[1]));

create policy "scale photos: scale deletes"
  on storage.objects for delete to authenticated
  using (bucket_id = 'scale-photos' and public.scale_is_device((storage.foldername(name))[1]));
