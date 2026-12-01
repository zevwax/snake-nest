-- Update only when no match is underway: older clients cannot interpret these cards.
do $$
declare d text; j text;
begin
 if exists(select 1 from public.snake_nest_matches where status='playing' or (status='waiting' and last1>=now()-interval '30 seconds')) then
  raise exception 'Active Snake Nest matches exist; retry after they finish';
 end if;
 select pg_get_functiondef('public.snake_nest_duel(text,text,integer,integer)'::regprocedure) into d;
 select pg_get_functiondef('public.snake_nest_join(jsonb)'::regprocedure) into j;
 if position('attack_value:=1+bonus;' in d)=0 or position('when ''siren'' then 2 else 999' in d)=0 or position('''alpha'',''poison'',''siren''))' in j)=0 then
  raise exception 'Unexpected duel definition';
 end if;
 d:=replace(d, 'when ''siren'' then 2 else 999', 'when ''siren'' then 2 when ''armor'' then 6 when ''cobra'' then 6 when ''flyer'' then 2 else 999');
 d:=replace(d, 'attack_value:=1+bonus;', 'attack_value:=greatest(0,1+bonus-case when enemy_board->n->>''id''=''cobra'' then 1 else 0 end);');
 d:=replace(d, 'if victim=''null''::jsonb then', 'if victim=''null''::jsonb or cid=''flyer'' then');
 d:=replace(d, 'hp:=case when cid=''poison'' then 0 else (victim->>''hp'')::int-attack_value end;', 'hp:=case when cid=''poison'' and attack_value>0 then 0 else (victim->>''hp'')::int-greatest(0,attack_value-case when victim->>''id''=''armor'' then 1 else 0 end) end;');
 j:=replace(j, '''alpha'',''poison'',''siren''))', '''alpha'',''poison'',''siren'',''armor'',''cobra'',''flyer''))');
 execute d; execute j;
end $$;
