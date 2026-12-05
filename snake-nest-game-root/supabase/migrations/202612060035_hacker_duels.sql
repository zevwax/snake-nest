-- The v3 queue is isolated from older clients: those clients cannot render or
-- enforce Hacker and therefore must never be paired with v3 clients.
alter table public.snake_nest_matches
  add column match_protocol integer not null default 2,
  add column account1_prior_battles bigint,
  add column account2_prior_battles bigint,
  add column account1_count_finalized boolean not null default false,
  add column hacker_placed1 boolean not null default false,
  add column hacker_placed2 boolean not null default false;

-- Keep the legacy selected-deck matchmaking queue separate.
do $$
declare definition text; needle text := 'where status=''waiting'' and selected_deck is not null';
begin
 select pg_get_functiondef('public.snake_nest_join_impl(jsonb)'::regprocedure) into definition;
 if position(needle in definition)=0 then raise exception 'Unexpected join implementation'; end if;
 execute replace(definition,needle,needle || ' and match_protocol=2');
end $$;

-- Reconcile link state on each RPC and place Hacker only at turn boundaries.
-- victim is the index of the unlinked player; Hacker occupies the opposing row.
create function public.snake_nest_hacker_reconcile(match_id uuid, turn_start boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare m public.snake_nest_matches%rowtype; s jsonb; victim integer; owner integer; uid uuid; prior bigint; placed boolean; linked boolean; lane integer; board jsonb; changed boolean:=false;
begin
 select * into m from public.snake_nest_matches where id=match_id for update;
 if not found or m.status<>'playing' or m.match_protocol<>3 then return; end if;
 s:=m.state;
 for victim in 0..1 loop
  uid:=case victim when 0 then m.account1 else m.account2 end;
  prior:=case victim when 0 then m.account1_prior_battles else m.account2_prior_battles end;
  placed:=case victim when 0 then m.hacker_placed1 else m.hacker_placed2 end;
  owner:=1-victim;
  select coalesce(p.linked_email is not null or (u.email_confirmed_at is not null and u.email not like '%@snake-nest.invalid'),false) into linked
   from public.snake_nest_profiles p join auth.users u on u.id=p.id where p.id=uid;
  board:=s->'players'->owner->'board';
  if linked then
   for lane in 0..3 loop
    if board->lane->>'id'='hacker' and (board->lane->>'hacker_target')::integer=victim then
      board:=jsonb_set(board,array[lane::text],'null'::jsonb); changed:=true;
    end if;
   end loop;
  elsif turn_start and not placed and uid is not null and prior>=1 and (s->>'turn')::integer=owner then
   for lane in 0..3 loop
    if board->lane='null'::jsonb then
      board:=jsonb_set(board,array[lane::text],jsonb_build_object('id','hacker','hp',999,'max_hp',999,'hacker_target',victim));
      if victim=0 then m.hacker_placed1:=true; else m.hacker_placed2:=true; end if;
      changed:=true; exit;
    end if;
   end loop;
  end if;
  s:=jsonb_set(s,array['players',owner::text,'board'],board);
 end loop;
 if changed then update public.snake_nest_matches set state=s,hacker_placed1=m.hacker_placed1,hacker_placed2=m.hacker_placed2 where id=m.id; end if;
end $$;
revoke all on function public.snake_nest_hacker_reconcile(uuid,boolean) from public,anon,authenticated,service_role;

create function public.snake_nest_join_v3(selected jsonb,client_version integer,prior_battles bigint) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare m public.snake_nest_matches%rowtype; uid uuid:=auth.uid(); secret text; s jsonb; a jsonb; b jsonb;
begin
 if client_version is null or client_version < coalesce((select latest_version from public.snake_nest_release where singleton),10000) then return jsonb_build_object('error','Update required','latest_version',(select latest_version from public.snake_nest_release where singleton)); end if;
 if uid is null then return jsonb_build_object('error','Authentication required'); end if;
 if prior_battles is null or prior_battles<0 or prior_battles>1000000000 then return jsonb_build_object('error','Invalid battle count'); end if;
 if selected is null or jsonb_typeof(selected)<>'array' then return jsonb_build_object('error','Invalid deck'); end if;
 if jsonb_array_length(selected)<1 or jsonb_array_length(selected)>8 or exists(select 1 from jsonb_array_elements(selected) c where jsonb_typeof(c)<>'string' or c #>> '{}' not in ('snake','double','alpha','poison','siren','armor','cobra','flyer','masochist','anteater','moon')) then return jsonb_build_object('error','Invalid deck'); end if;
 perform pg_catalog.pg_advisory_xact_lock(70283912);
 secret:=replace(gen_random_uuid()::text,'-','')||replace(gen_random_uuid()::text,'-','');
 select * into m from public.snake_nest_matches where match_protocol=3 and status='waiting' and account1<>uid and last1>=now()-interval '30 seconds' order by created_at for update limit 1;
 if not found then
  insert into public.snake_nest_matches(p1,selected_deck,match_protocol,account1,account1_prior_battles) values(pg_catalog.md5(secret),selected,3,uid,prior_battles);
  return jsonb_build_object('status','waiting','token',secret);
 end if;
 select coalesce(jsonb_agg(value order by random()),'[]'::jsonb) into a from jsonb_array_elements(m.selected_deck);
 select coalesce(jsonb_agg(value order by random()),'[]'::jsonb) into b from jsonb_array_elements(selected);
 s:=jsonb_build_object('turn',0,'round',1,'winner',null,'players',jsonb_build_array(
  jsonb_build_object('hp',9,'energy',2,'board','[null,null,null,null]'::jsonb,'hand',coalesce((select jsonb_agg(value order by ord) from jsonb_array_elements(a) with ordinality t(value,ord) where ord<=4),'[]'::jsonb),'deck',coalesce((select jsonb_agg(value order by ord) from jsonb_array_elements(a) with ordinality t(value,ord) where ord>4),'[]'::jsonb),'discard','[]'::jsonb),
  jsonb_build_object('hp',9,'energy',2,'board','[null,null,null,null]'::jsonb,'hand',coalesce((select jsonb_agg(value order by ord) from jsonb_array_elements(b) with ordinality t(value,ord) where ord<=4),'[]'::jsonb),'deck',coalesce((select jsonb_agg(value order by ord) from jsonb_array_elements(b) with ordinality t(value,ord) where ord>4),'[]'::jsonb),'discard','[]'::jsonb)));
 update public.snake_nest_matches set p2=pg_catalog.md5(secret),last2=now(),status='playing',state=s,account2=uid,account2_prior_battles=prior_battles where id=m.id;
 perform public.snake_nest_hacker_reconcile(m.id,true);
 return jsonb_build_object('status','matched','token',secret);
end $$;
revoke all on function public.snake_nest_join_v3(jsonb,integer,bigint) from public,anon;
grant execute on function public.snake_nest_join_v3(jsonb,integer,bigint) to authenticated;

create function public.snake_nest_duel_v3(op text,client_version integer,token text default null,lane integer default null,card_index integer default null,prior_battles bigint default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare m public.snake_nest_matches%rowtype; uid uuid:=auth.uid(); who int; before_turn int; after_turn int; result jsonb; board jsonb;
begin
 if uid is null then return jsonb_build_object('error','Authentication required'); end if;
 if op not in ('poll','play','end','leave','discard_hand','discard_board') then return jsonb_build_object('error','Invalid operation'); end if;
 if prior_battles is null or prior_battles<0 or prior_battles>1000000000 then return jsonb_build_object('error','Invalid battle count'); end if;
 if client_version is null or client_version < coalesce((select latest_version from public.snake_nest_release where singleton),10000) then return jsonb_build_object('error','Update required','latest_version',(select latest_version from public.snake_nest_release where singleton)); end if;
 if token is null or length(token)<>64 then return jsonb_build_object('error','Invalid session'); end if;
 select * into m from public.snake_nest_matches where match_protocol=3 and (p1=pg_catalog.md5(token) or p2=pg_catalog.md5(token)) for update;
 if not found then return jsonb_build_object('error','Session expired'); end if;
 who:=case when m.p1=pg_catalog.md5(token) then 0 else 1 end;
 if uid is distinct from (case who when 0 then m.account1 else m.account2 end) then return jsonb_build_object('error','Invalid session'); end if;
 if who=0 and not m.account1_count_finalized then
  update public.snake_nest_matches set account1_prior_battles=greatest(account1_prior_battles,prior_battles),account1_count_finalized=(m.status='playing') where id=m.id;
 end if;
 if m.status='playing' then
  perform public.snake_nest_hacker_reconcile(m.id,false);
  select * into m from public.snake_nest_matches where id=m.id;
  board:=m.state->'players'->who->'board';
  if op='discard_board' and lane between 0 and 3 and board->lane->>'id'='hacker' then return jsonb_build_object('error','This card cannot be sacrificed'); end if;
  before_turn:=(m.state->>'turn')::int;
 end if;
 result:=public.snake_nest_duel_impl(op,token,lane,card_index);
 if result->>'status'='playing' then
  after_turn:=(result->>'turn')::int;
  if before_turn is not null and after_turn<>before_turn then perform public.snake_nest_hacker_reconcile(m.id,true); end if;
  select * into m from public.snake_nest_matches where id=m.id;
  result:=public.snake_nest_event_view(m.state,who,m.status);
 end if;
 return result;
end $$;
revoke all on function public.snake_nest_duel_v3(text,integer,text,integer,integer,bigint) from public,anon;
grant execute on function public.snake_nest_duel_v3(text,integer,text,integer,integer,bigint) to authenticated;

-- Tokens from the isolated protocol must not be usable with legacy duel rules.
create or replace function public.snake_nest_duel_v2(op text,client_version integer,token text default null,lane integer default null,card_index integer default null) returns jsonb
language plpgsql security definer set search_path = '' as $$
begin
 if client_version is null or client_version < coalesce((select latest_version from public.snake_nest_release where singleton),10000) then return jsonb_build_object('error','Update required','latest_version',(select latest_version from public.snake_nest_release where singleton)); end if;
 if token is not null and exists(select 1 from public.snake_nest_matches where match_protocol=3 and (p1=pg_catalog.md5(token) or p2=pg_catalog.md5(token))) then return jsonb_build_object('error','Invalid session'); end if;
 return public.snake_nest_duel_impl(op,token,lane,card_index);
end $$;
