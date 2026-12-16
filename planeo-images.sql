-- Planéo : images dans les pages (projets, apprentissages).
-- À lancer une seule fois dans Supabase > SQL Editor > New query > Run.
-- Crée un espace de fichiers privé « planeo » : chacun ne voit que ses propres images.

insert into storage.buckets (id, name, public)
values ('planeo', 'planeo', false)
on conflict (id) do nothing;

drop policy if exists "planeo lire ses images" on storage.objects;
drop policy if exists "planeo ajouter ses images" on storage.objects;
drop policy if exists "planeo effacer ses images" on storage.objects;

create policy "planeo lire ses images" on storage.objects
  for select to authenticated
  using (bucket_id = 'planeo' and (storage.foldername(name))[1] = auth.uid()::text);

create policy "planeo ajouter ses images" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'planeo' and (storage.foldername(name))[1] = auth.uid()::text);

create policy "planeo effacer ses images" on storage.objects
  for delete to authenticated
  using (bucket_id = 'planeo' and (storage.foldername(name))[1] = auth.uid()::text);
