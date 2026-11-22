-- Dedicated Snake Nest project only. Public clients may call the function, but
-- cannot read the table; random session tokens are returned only to their owner.
create table public.snake_nest_matches (
 id uuid primary key default gen_random_uuid(), p1 text not null unique, p2 text unique,
 last1 timestamptz not null default now(), last2 timestamptz,
 status text not null default 'waiting', state jsonb, created_at timestamptz not null default now()
);
alter table public.snake_nest_matches enable row level security;
revoke all on public.snake_nest_matches from anon, authenticated;

create function public.snake_nest_duel(op text, token text default null, lane integer default null, card_index integer default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
 m public.snake_nest_matches%rowtype;
 secret text; who int; other int; s jsonb; me jsonb; foe jsonb; board jsonb; enemy_board jsonb;
 unit jsonb; victim jsonb; cid text; sig text; cost int; attack_value int; hits int; n int; j int; bonus int;
 deck jsonb; hand jsonb; discard jsonb; hp int; winner int; result jsonb;
begin
 if op not in ('join','poll','play','end','leave') then return jsonb_build_object('error','Invalid operation'); end if;
 if op = 'join' then
  perform pg_advisory_xact_lock(70283912);
  delete from public.snake_nest_matches where (status = 'waiting' and last1 < now() - interval '30 seconds') or (status = 'finished' and created_at < now() - interval '1 day');
  secret := replace(gen_random_uuid()::text,'-','') || replace(gen_random_uuid()::text,'-','');
  select * into m from public.snake_nest_matches where status = 'waiting' order by created_at for update skip locked limit 1;
  if not found then
   insert into public.snake_nest_matches(p1) values (md5(secret)) returning * into m;
   return jsonb_build_object('status','waiting','token',secret);
  end if;
  s := '{"turn":0,"round":1,"winner":null,"players":[{"hp":8,"energy":3,"board":[null,null,null,null],"hand":["snake","double","alpha"],"deck":["snake","snake","snake","snake","snake"],"discard":[]},{"hp":8,"energy":3,"board":[null,null,null,null],"hand":["snake","double","alpha"],"deck":["snake","snake","snake","snake","snake"],"discard":[]}]}'::jsonb;
  update public.snake_nest_matches set p2=md5(secret), last2=now(), status='playing', state=s where id=m.id;
  return jsonb_build_object('status','matched','token',secret);
 end if;
 if token is null or length(token) != 64 then return jsonb_build_object('error','Invalid session'); end if;
 select * into m from public.snake_nest_matches where p1=md5(token) or p2=md5(token) for update;
 if not found then return jsonb_build_object('error','Session expired'); end if;
 who := case when m.p1=md5(token) then 0 else 1 end; other := 1-who;
 if who=0 then update public.snake_nest_matches set last1=now() where id=m.id; else update public.snake_nest_matches set last2=now() where id=m.id; end if;
 if m.status='waiting' then
  if op='leave' then delete from public.snake_nest_matches where id=m.id; return jsonb_build_object('status','left'); end if;
  return jsonb_build_object('status','waiting');
 end if;
 s:=m.state;
 if m.status='playing' and ((who=0 and m.last2 < now()-interval '90 seconds') or (who=1 and m.last1 < now()-interval '90 seconds')) then
  m.status:='finished'; s:=jsonb_set(s,'{winner}',to_jsonb(who));
 end if;
 if m.status='playing' and op='leave' then m.status:='finished'; s:=jsonb_set(s,'{winner}',to_jsonb(other)); end if;
 if m.status='playing' and op in ('play','end') then
  if (s->>'turn')::int != who then return jsonb_build_object('error','Not your turn'); end if;
  me:=s->'players'->who; foe:=s->'players'->other; board:=me->'board'; enemy_board:=foe->'board'; hand:=me->'hand';
  if op='play' then
   if lane is null or lane<0 or lane>3 or card_index is null or card_index<0 or card_index>=jsonb_array_length(hand) then return jsonb_build_object('error','Invalid card or lane'); end if;
   if board->lane != 'null'::jsonb then return jsonb_build_object('error','Lane occupied'); end if;
   for n in 0..3 loop
    if enemy_board->n->>'id'='siren' and board->n='null'::jsonb and lane!=n then return jsonb_build_object('error','Siren requires its opposing lane'); end if;
   end loop;
   cid:=hand->>card_index; cost:=case cid when 'snake' then 1 when 'double' then 2 when 'alpha' then 2 when 'poison' then 2 when 'siren' then 2 else 999 end;
   if (me->>'energy')::int<cost then return jsonb_build_object('error','Not enough energy'); end if;
   unit:=jsonb_build_object('id',cid,'hp',case cid when 'alpha' then 3 when 'poison' then 1 else 2 end);
   board:=jsonb_set(board,array[lane::text],unit); me:=jsonb_set(me,'{board}',board); me:=jsonb_set(me,'{hand}',hand-card_index); me:=jsonb_set(me,'{energy}',to_jsonb((me->>'energy')::int-cost));
  else
   for n in 0..3 loop
    unit:=board->n;
    if unit='null'::jsonb then continue; end if;
    cid:=unit->>'id'; bonus:=0;
    if n>0 and board->(n-1)->>'id'='alpha' then bonus:=bonus+1; end if;
    if n<3 and board->(n+1)->>'id'='alpha' then bonus:=bonus+1; end if;
    attack_value:=1+bonus; hits:=case when cid='double' then 2 else 1 end;
    for j in 1..hits loop
     victim:=enemy_board->n;
     if victim='null'::jsonb then
      foe:=jsonb_set(foe,'{hp}',to_jsonb((foe->>'hp')::int-attack_value));
     else
      hp:=case when cid='poison' then 0 else (victim->>'hp')::int-attack_value end;
      if hp<=0 then
       foe:=jsonb_set(foe,'{discard}',(foe->'discard') || jsonb_build_array(victim->>'id'));
       enemy_board:=jsonb_set(enemy_board,array[n::text],'null'::jsonb);
      else enemy_board:=jsonb_set(enemy_board,array[n::text],jsonb_set(victim,'{hp}',to_jsonb(hp))); end if;
     end if;
    end loop;
   end loop;
   foe:=jsonb_set(foe,'{board}',enemy_board);
   if (foe->>'hp')::int<=0 then m.status:='finished'; s:=jsonb_set(s,'{winner}',to_jsonb(who));
   else
    s:=jsonb_set(s,'{turn}',to_jsonb(other)); s:=jsonb_set(s,'{round}',to_jsonb((s->>'round')::int+1));
    foe:=jsonb_set(foe,'{energy}','3'::jsonb); deck:=foe->'deck'; discard:=foe->'discard';
    if jsonb_array_length(deck)=0 and jsonb_array_length(discard)>0 then deck:=discard; foe:=jsonb_set(foe,'{discard}','[]'::jsonb); end if;
    if jsonb_array_length(deck)>0 and jsonb_array_length(foe->'hand')<7 then foe:=jsonb_set(foe,'{hand}',(foe->'hand') || jsonb_build_array(deck->>0)); deck:=deck-0; end if;
    foe:=jsonb_set(foe,'{deck}',deck);
   end if;
  end if;
  s:=jsonb_set(s,array['players',who::text],me); s:=jsonb_set(s,array['players',other::text],foe);
 end if;
 update public.snake_nest_matches set status=m.status,state=s where id=m.id;
 me:=s->'players'->who; foe:=s->'players'->other;
 result:=jsonb_build_object('status',m.status,'player',who,'turn',(s->>'turn')::int,'round',(s->>'round')::int,'winner',s->'winner','me',me,'enemy',jsonb_build_object('hp',foe->'hp','board',foe->'board','hand_count',jsonb_array_length(foe->'hand')));
 return result;
end; $$;
revoke all on function public.snake_nest_duel(text,text,integer,integer) from public;
grant execute on function public.snake_nest_duel(text,text,integer,integer) to anon, authenticated, service_role;
