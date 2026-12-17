-- Planéo : page Business partagée entre plusieurs comptes.
-- À lancer une seule fois dans le projet Supabase de GIVRE (cnoaizuvnfaavjgnxubi) > SQL Editor > New query > Run.

create table if not exists public.gb_shared(
  id uuid primary key default gen_random_uuid(),
  kind text not null default 'business',
  members uuid[] not null,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);
alter table public.gb_shared enable row level security;
drop policy if exists gb_shared_select on public.gb_shared;
drop policy if exists gb_shared_update on public.gb_shared;
create policy gb_shared_select on public.gb_shared for select to authenticated using (auth.uid() = any(members));
create policy gb_shared_update on public.gb_shared for update to authenticated using (auth.uid() = any(members)) with check (auth.uid() = any(members));
grant select, update on public.gb_shared to authenticated;

-- Partager sa page Business avec un pseudo (crée l'espace commun s'il n'existe pas encore).
create or replace function public.gb_share_business(p_pseudo text, p_data jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare target uuid; sid uuid;
begin
  if auth.uid() is null then raise exception 'Pas connecté'; end if;
  select id into target from auth.users
    where lower(email) = lower(trim(p_pseudo)) || '@clercmilo1-commits.github.io';
  if target is null then raise exception 'Pseudo introuvable'; end if;
  if target = auth.uid() then raise exception 'C''est ton propre pseudo'; end if;
  if exists(select 1 from gb_shared where kind = 'business' and target = any(members) and not (auth.uid() = any(members))) then
    raise exception 'Cette personne partage déjà son Business avec quelqu''un d''autre';
  end if;
  select id into sid from gb_shared where kind = 'business' and auth.uid() = any(members) limit 1;
  if sid is null then
    insert into gb_shared(kind, members, data) values ('business', array[auth.uid(), target], coalesce(p_data, '{}'::jsonb)) returning id into sid;
  elsif not exists(select 1 from gb_shared where id = sid and target = any(members)) then
    update gb_shared set members = array_append(members, target) where id = sid;
  end if;
  return sid;
end $$;

-- Pseudos des membres d'un espace commun.
create or replace function public.gb_shared_members(p_id uuid)
returns setof text language sql security definer set search_path = public as $$
  select coalesce(u.raw_user_meta_data->>'pseudo', split_part(u.email, '@', 1))
  from gb_shared s join auth.users u on u.id = any(s.members)
  where s.id = p_id and auth.uid() = any(s.members);
$$;

-- Quitter l'espace commun (on garde une copie chez soi).
create or replace function public.gb_leave_shared(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update gb_shared set members = array_remove(members, auth.uid()) where id = p_id and auth.uid() = any(members);
  delete from gb_shared where id = p_id and cardinality(members) < 2;
end $$;

grant execute on function public.gb_share_business(text, jsonb) to authenticated;
grant execute on function public.gb_shared_members(uuid) to authenticated;
grant execute on function public.gb_leave_shared(uuid) to authenticated;

-- Images : un membre peut voir les images des autres membres de son espace commun.
drop policy if exists "planeo lire images partagees" on storage.objects;
create policy "planeo lire images partagees" on storage.objects
  for select to authenticated
  using (bucket_id = 'planeo' and exists(
    select 1 from public.gb_shared s
    where auth.uid() = any(s.members) and (storage.foldername(name))[1] = any(select m::text from unnest(s.members) m)));

notify pgrst, 'reload schema';
