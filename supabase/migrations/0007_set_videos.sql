-- Meet Prep Log · set videos (already applied to the meet-prep-log project)
--
-- Clips stay on the phone. When a lifter taps "Share with coach", that one clip is
-- uploaded to the private bucket set-videos at <their user id>/<video id>.<ext>.
-- The lifter can read, replace and delete their own clips; a linked coach can read them.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('set-videos', 'set-videos', false, 52428800,
        array['video/mp4', 'video/quicktime', 'video/3gpp', 'video/webm'])
on conflict (id) do nothing;

create policy "set videos: owner reads" on storage.objects for select to authenticated
  using (bucket_id = 'set-videos' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "set videos: owner uploads" on storage.objects for insert to authenticated
  with check (bucket_id = 'set-videos' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "set videos: owner replaces" on storage.objects for update to authenticated
  using (bucket_id = 'set-videos' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'set-videos' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "set videos: owner removes" on storage.objects for delete to authenticated
  using (bucket_id = 'set-videos' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- Compared as text, so a folder name that is not a user id can never cause an error.
create policy "set videos: linked coach reads" on storage.objects for select to authenticated
  using (
    bucket_id = 'set-videos'
    and exists (
      select 1 from public.coach_links l
      where l.coach_id = (select auth.uid())
        and l.athlete_id::text = (storage.foldername(name))[1]
    )
  );
