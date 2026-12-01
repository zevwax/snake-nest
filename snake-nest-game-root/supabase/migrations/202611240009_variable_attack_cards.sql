do $$
declare d text; j text;
begin
 if exists(select 1 from public.snake_nest_matches where status='playing' or (status='waiting' and last1>=now()-interval '30 seconds')) then
  raise exception 'Active Snake Nest matches exist; retry after they finish';
 end if;
 select pg_get_functiondef('public.snake_nest_duel(text,text,integer,integer)'::regprocedure) into d;
 select pg_get_functiondef('public.snake_nest_join(jsonb)'::regprocedure) into j;
 if position('attack_value:=greatest(0,1+bonus-case' in d)=0 or position('when ''flyer'' then 2 else 999' in d)=0 or position('''armor'',''cobra'',''flyer''))' in j)=0 then
  raise exception 'Unexpected duel definition';
 end if;
 d:=replace(d, 'when ''flyer'' then 2 else 999', 'when ''flyer'' then 2 when ''masochist'' then 2 when ''anteater'' then 4 when ''moon'' then 4 else 999');
 d:=replace(d, 'attack_value:=greatest(0,1+bonus-case', $r$attack_value:=greatest(0,(case cid
  when 'masochist' then greatest(0, coalesce((unit->>'max_hp')::int,(unit->>'hp')::int)-(unit->>'hp')::int)
  when 'anteater' then (select count(*)::int from jsonb_array_elements(board) v where v <> 'null'::jsonb)
  when 'moon' then (select count(*)::int from jsonb_array_elements(board) v where v = 'null'::jsonb)
  else 1 end)+bonus-case$r$);
 j:=replace(j, '''armor'',''cobra'',''flyer''))', '''armor'',''cobra'',''flyer'',''masochist'',''anteater'',''moon''))');
 execute d; execute j;
end $$;
