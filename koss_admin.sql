-- KOSS : autorisations + administrateur général (blocage d'une entreprise)
-- À lancer UNE fois dans Supabase -> SQL Editor.

grant usage on schema public to authenticated;
grant select, insert, update on public.shop_records to authenticated;

create table if not exists public.owners (
  user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.owners enable row level security;

create table if not exists public.shop_access (
  user_id uuid primary key references auth.users(id) on delete cascade,
  blocked boolean not null default false,
  note text,
  updated_at timestamptz not null default now()
);
alter table public.shop_access enable row level security;
grant select on public.shop_access to authenticated;
drop policy if exists access_read on public.shop_access;
create policy access_read on public.shop_access for select to authenticated
  using (user_id = auth.uid());

create or replace function public.is_owner()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.owners where user_id = auth.uid());
$$;
revoke all on function public.is_owner() from public;
grant execute on function public.is_owner() to authenticated;

create or replace function public.not_blocked()
returns boolean language sql stable security definer set search_path = public as $$
  select not exists (select 1 from public.shop_access a where a.user_id = auth.uid() and a.blocked);
$$;
revoke all on function public.not_blocked() from public;
grant execute on function public.not_blocked() to authenticated;

drop policy if exists shop_read on public.shop_records;
drop policy if exists shop_insert on public.shop_records;
drop policy if exists shop_update on public.shop_records;
create policy shop_read on public.shop_records for select
  using (shop_id = auth.uid() and public.not_blocked());
create policy shop_insert on public.shop_records for insert
  with check (shop_id = auth.uid() and public.not_blocked());
create policy shop_update on public.shop_records for update
  using (shop_id = auth.uid() and public.not_blocked())
  with check (shop_id = auth.uid() and public.not_blocked());

create or replace function public.owner_list_clients()
returns table (user_id uuid, email text, created_at timestamptz, last_sign_in timestamptz,
               blocked boolean, note text, records bigint, sessions bigint, last_seen timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  return query
    select u.id, u.email::text, u.created_at, u.last_sign_in_at,
           coalesce(a.blocked, false), a.note,
           (select count(*) from public.shop_records r where r.shop_id = u.id),
           (select count(*) from auth.sessions s where s.user_id = u.id),
           (select max(s.updated_at) from auth.sessions s where s.user_id = u.id)
    from auth.users u
    left join public.shop_access a on a.user_id = u.id
    order by u.created_at desc;
end; $$;
revoke all on function public.owner_list_clients() from public;
grant execute on function public.owner_list_clients() to authenticated;

create or replace function public.owner_set_block(p_user uuid, p_blocked boolean, p_note text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.is_owner() then raise exception 'forbidden'; end if;
  if p_blocked and p_user = auth.uid() then raise exception 'self_block'; end if;
  insert into public.shop_access(user_id, blocked, note, updated_at)
  values (p_user, p_blocked, p_note, now())
  on conflict on constraint shop_access_pkey
  do update set blocked = excluded.blocked, note = excluded.note, updated_at = now();
end; $$;
revoke all on function public.owner_set_block(uuid, boolean, text) from public;
grant execute on function public.owner_set_block(uuid, boolean, text) to authenticated;

-- Administrateur général : VOTRE compte (changez l'adresse si besoin)
insert into public.owners(user_id)
select id from auth.users where lower(email) = lower('kossmatum18@gmail.com')
on conflict do nothing;
