-- ReLoop update 4: security hardening. Run once in Supabase > SQL Editor (new query).
-- Stops people from ordering their own listings (the server enforces this, not just the website).
create or replace function place_order(p_items jsonb, p_slot text) returns orders
language plpgsql security definer set search_path = public as $$
declare it jsonb; l listings; q numeric; sub numeric := 0; snap jsonb := '[]'::jsonb; owners uuid[] := '{}'; o orders;
begin
  if auth.uid() is null then raise exception 'Sign in to place an order'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'Your cart is empty'; end if;
  for it in select value from jsonb_array_elements(p_items) loop
    q := floor((it->>'qty')::numeric);
    if q < 1 then raise exception 'Invalid quantity'; end if;
    select * into l from listings where id = (it->>'id')::bigint for update;
    if not found then raise exception 'A listing is no longer available'; end if;
    if l.owner = auth.uid() then raise exception 'You cannot order your own listing'; end if;
    if l.kg < q then raise exception 'Only % kg of % left', l.kg, l.title; end if;
    update listings set kg = kg - q where id = l.id;
    sub := sub + l.price * q;
    if l.owner is not null and not (l.owner = any(owners)) then owners := owners || l.owner; end if;
    snap := snap || jsonb_build_array(jsonb_build_object('t', l.title, 'c', l.category, 'qty', q, 'p', l.price));
  end loop;
  insert into orders(code, total, slot, items, seller_ids)
  values ('RL' || upper(substr(md5(random()::text || clock_timestamp()::text), 1, 6)), round(sub * 1.08, 2), p_slot, snap, owners)
  returning * into o;
  return o;
end $$;
revoke all on function place_order(jsonb, text) from public;
grant execute on function place_order(jsonb, text) to authenticated;
