-- Selected-deck matchmaking is separate from the legacy join RPC, so matches
-- already in progress and older clients are not modified or mixed with it.
alter table public.snake_nest_matches add column selected_deck jsonb;
create function public.snake_nest_join(selected jsonb) returns jsonb
language plpgsql security definer set search_path=public,pg_temp as $$
declare m public.snake_nest_matches%rowtype; secret text; s jsonb; a jsonb; b jsonb;
begin
 if selected is null or jsonb_typeof(selected) <> 'array' then return jsonb_build_object('error','Invalid deck'); end if;
 if jsonb_array_length(selected) < 1 or jsonb_array_length(selected) > 8 or exists (
  select 1 from jsonb_array_elements(selected) c where jsonb_typeof(c) <> 'string' or c #>> '{}' not in ('snake','double','alpha','poison','siren')
 ) then return jsonb_build_object('error','Invalid deck'); end if;
 perform pg_advisory_xact_lock(70283912);
 secret := replace(gen_random_uuid()::text,'-','') || replace(gen_random_uuid()::text,'-','');
 select * into m from public.snake_nest_matches where status='waiting' and selected_deck is not null and last1 >= now()-interval '30 seconds' order by created_at for update limit 1;
 if not found then
  insert into public.snake_nest_matches(p1,selected_deck) values(md5(secret),selected) returning * into m;
  return jsonb_build_object('status','waiting','token',secret);
 end if;
 select coalesce(jsonb_agg(value order by random()),'[]'::jsonb) into a from jsonb_array_elements(m.selected_deck);
 select coalesce(jsonb_agg(value order by random()),'[]'::jsonb) into b from jsonb_array_elements(selected);
 s := jsonb_build_object('turn',0,'round',1,'winner',null,'players',jsonb_build_array(
   jsonb_build_object('hp',9,'energy',3,'board','[null,null,null,null]'::jsonb,'hand',coalesce((select jsonb_agg(value order by ord) from jsonb_array_elements(a) with ordinality t(value,ord) where ord<=3),'[]'::jsonb),'deck',coalesce((select jsonb_agg(value order by ord) from jsonb_array_elements(a) with ordinality t(value,ord) where ord>3),'[]'::jsonb),'discard','[]'::jsonb),
   jsonb_build_object('hp',9,'energy',3,'board','[null,null,null,null]'::jsonb,'hand',coalesce((select jsonb_agg(value order by ord) from jsonb_array_elements(b) with ordinality t(value,ord) where ord<=3),'[]'::jsonb),'deck',coalesce((select jsonb_agg(value order by ord) from jsonb_array_elements(b) with ordinality t(value,ord) where ord>3),'[]'::jsonb),'discard','[]'::jsonb)));
 update public.snake_nest_matches set p2=md5(secret),last2=now(),status='playing',state=s where id=m.id;
 return jsonb_build_object('status','matched','token',secret);
end $$;
revoke all on function public.snake_nest_join(jsonb) from public;
grant execute on function public.snake_nest_join(jsonb) to anon,authenticated,service_role;
