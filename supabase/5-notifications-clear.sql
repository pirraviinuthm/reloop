-- ReLoop update 5: lets users clear their own notifications ("Clear all" in the bell menu).
-- Run once in Supabase > SQL Editor (new query). Safe to run again.
drop policy if exists "Users can delete their own notifications" on public.notifications;
create policy "Users can delete their own notifications" on public.notifications
  for delete to authenticated using (auth.uid() = user_id);
-- let members actually delete their own notifications (the policy above needs this permission too)
grant delete on public.notifications to authenticated;
