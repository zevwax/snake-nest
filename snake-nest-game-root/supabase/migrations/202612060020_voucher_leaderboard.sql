-- Voucher discovery reports are account-scoped and idempotent. Offline clients
-- report their local acquisition timestamp; this is not cheat-resistant.
create table public.snake_nest_voucher_events (
  user_id uuid not null references auth.users(id) on delete cascade,
  event_id uuid not null,
  card_id text not null check (card_id in ('snake','double','alpha','poison','siren','armor','cobra','flyer','masochist','anteater','moon')),
  acquired_at timestamptz not null,
  primary key (user_id, event_id)
);
create index snake_nest_voucher_events_acquired_idx on public.snake_nest_voucher_events (acquired_at, user_id);
alter table public.snake_nest_voucher_events enable row level security;
revoke all on public.snake_nest_voucher_events from public, anon, authenticated;

create function public.snake_nest_report_vouchers(events jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare item jsonb; uid uuid := auth.uid(); ts timestamptz; eid uuid; card text;
begin
  if uid is null then raise exception 'Authentication required'; end if;
  if events is null or jsonb_typeof(events) <> 'array' or jsonb_array_length(events) > 100 then raise exception 'Invalid events'; end if;
  for item in select value from jsonb_array_elements(events) loop
    eid := (item->>'id')::uuid;
    card := item->>'card';
    ts := to_timestamp((item->>'time')::bigint);
    if eid is null or card is null or ts is null or ts > now() + interval '5 minutes' or ts < now() - interval '365 days' then raise exception 'Invalid event'; end if;
    insert into public.snake_nest_voucher_events(user_id,event_id,card_id,acquired_at)
    values (uid,eid,card,ts) on conflict (user_id,event_id) do nothing;
  end loop;
  return jsonb_build_object('ok',true);
end $$;

create function public.snake_nest_voucher_top() returns jsonb
language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('username', username, 'count', count) order by count desc, username), '[]'::jsonb)
  from (
    select p.username, count(*)::integer as count
    from public.snake_nest_voucher_events e join public.snake_nest_profiles p on p.id=e.user_id
    where e.acquired_at >= now() - interval '14 days' and e.acquired_at <= now()
    group by p.id,p.username order by count desc,p.username limit 100
  ) ranking
$$;
revoke all on function public.snake_nest_report_vouchers(jsonb) from public,anon;
revoke all on function public.snake_nest_voucher_top() from public,anon;
grant execute on function public.snake_nest_report_vouchers(jsonb), public.snake_nest_voucher_top() to authenticated;
