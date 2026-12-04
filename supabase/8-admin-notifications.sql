-- ReLoop update 8: notifications for the admin tools.
--   * Every admin is notified when a member reports a listing.
--   * The member who reported is told when an admin reviews it.
--   * A member is told when they are suspended or reactivated.
--   * Every member (and admin) is told when someone posts a new wanted request.
-- Run once in Supabase > SQL Editor (new query), after 7-admin-tools.sql. Safe to run again.
-- If a notification ever fails, the report or action itself still goes through.

-- 1. New report -> all admins
create or replace function notify_new_report() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  begin
    insert into notifications(user_id, title, body, link)
    select p.id,
           'New report: ' || coalesce(new.listing_title, 'a listing'),
           new.reason || coalesce(' · "' || left(new.details, 80) || '"', ''),
           'reports'
      from profiles p where p.role = 'admin';
  exception when others then null;
  end;
  return new;
end $$;
drop trigger if exists notify_new_report on reports;
create trigger notify_new_report after insert on reports
  for each row execute function notify_new_report();

-- 2. Report reviewed -> the member who reported it
create or replace function notify_report_reviewed() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.status = 'open' and new.status <> 'open' and new.reporter is not null then
    begin
      insert into notifications(user_id, title, body, link)
      values (new.reporter,
              'Your report was reviewed',
              case when new.status = 'removed'
                   then 'Thanks. "' || coalesce(new.listing_title, 'The listing') || '" has been removed from ReLoop.'
                   else 'Thanks. We checked "' || coalesce(new.listing_title, 'the listing') || '" and it can stay on ReLoop.' end,
              'market');
    exception when others then null;
    end;
  end if;
  return new;
end $$;
drop trigger if exists notify_report_reviewed on reports;
create trigger notify_report_reviewed after update on reports
  for each row execute function notify_report_reviewed();

-- 3. Suspended / reactivated -> the member
create or replace function notify_suspension() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.suspended is distinct from old.suspended then
    begin
      insert into notifications(user_id, title, body, link)
      values (new.id,
              case when new.suspended then 'Your account is suspended' else 'Your account is active again' end,
              case when new.suspended then 'You can still browse, but you cannot list materials or place orders. Contact the ReLoop team if you think this is a mistake.'
                   else 'You can list materials and place orders again.' end,
              'profile');
    exception when others then null;
    end;
  end if;
  return new;
end $$;
drop trigger if exists notify_suspension on profiles;
create trigger notify_suspension after update of suspended on profiles
  for each row execute function notify_suspension();

-- 4. New wanted request -> every member (except the person who posted it), and admins
create or replace function notify_new_wanted() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  begin
    -- every member except the poster
    insert into notifications(user_id, title, body, link)
    select p.id,
           'Someone needs ' || new.title,
           coalesce(new.who, 'A member') || ' is looking for ' || new.kg || ' kg'
             || coalesce(' in ' || nullif(new.area, ''), '') || '. Can you help?',
           'wanted'
      from profiles p
     where p.role <> 'admin' and p.id is distinct from new.owner;
    -- admins, so they can moderate new requests
    insert into notifications(user_id, title, body, link)
    select p.id, 'New wanted request: ' || new.title,
           coalesce(new.who, 'A member') || ' needs ' || new.kg || ' kg' || coalesce(' in ' || nullif(new.area, ''), '') || '.',
           'wanted'
      from profiles p where p.role = 'admin';
  exception when others then null;
  end;
  return new;
end $$;
drop trigger if exists notify_new_wanted on wanted;
create trigger notify_new_wanted after insert on wanted
  for each row execute function notify_new_wanted();
