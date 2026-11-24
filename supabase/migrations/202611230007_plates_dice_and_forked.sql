-- Refuse to modify active games; current matches use the previous rules.
do $$
declare d text; j text;
begin
 if exists(select 1 from public.snake_nest_matches where status='playing' or (status='waiting' and last1>=now()-interval '30 seconds')) then
  raise exception 'Active Snake Nest matches exist; retry after they finish';
 end if;
 select pg_get_functiondef('public.snake_nest_duel(text,text,integer,integer)'::regprocedure) into d;
 select pg_get_functiondef('public.snake_nest_join(jsonb)'::regprocedure) into j;
 if position('op in (''play'',''end'')' in d)=0 or position('unit:=jsonb_build_object(''id'',cid,''hp'',case cid' in d)=0 or position('''hp'',9,''energy'',3' in j)=0 then
  raise exception 'Unexpected duel definition';
 end if;
 d:=replace(d,'n int; j int; bonus int;', 'n int; j int; bonus int; tn int;');
 d:=replace(d,'''join'',''poll'',''play'',''end'',''leave''', '''join'',''poll'',''play'',''end'',''leave'',''discard_hand'',''discard_board''');
 d:=replace(d,'op in (''play'',''end'')', 'op in (''play'',''end'',''discard_hand'',''discard_board'')');
 d:=replace(d, '  if op=''play'' then', $r$  if op='discard_hand' then
   if card_index is null or card_index<0 or card_index>=jsonb_array_length(hand) then return jsonb_build_object('error','Invalid hand card'); end if;
   me:=jsonb_set(me,'{discard}',(me->'discard') || jsonb_build_array(hand->>card_index));
   me:=jsonb_set(me,'{hand}',hand-card_index); me:=jsonb_set(me,'{energy}',to_jsonb((me->>'energy')::int+1));
  elsif op='discard_board' then
   if lane is null or lane<0 or lane>3 or board->lane='null'::jsonb then return jsonb_build_object('error','Invalid board card'); end if;
   me:=jsonb_set(me,'{discard}',(me->'discard') || jsonb_build_array(board->lane->>'id'));
   board:=jsonb_set(board,array[lane::text],'null'::jsonb); me:=jsonb_set(me,'{board}',board);
   me:=jsonb_set(me,'{energy}',to_jsonb((me->>'energy')::int+2));
  elsif op='play' then$r$);
 d:=replace(d, 'cost:=case cid when ''snake'' then 1 when ''double'' then 2 when ''alpha'' then 2 when ''poison'' then 2', 'cost:=case cid when ''snake'' then 2 when ''double'' then 4 when ''alpha'' then 4 when ''poison'' then 5');
 d:=replace(d, 'unit:=jsonb_build_object(''id'',cid,''hp'',case cid when ''alpha'' then 3 when ''poison'' then 1 else 2 end);', 'hp:=1+floor(random()*6)::int; unit:=jsonb_build_object(''id'',cid,''hp'',hp,''max_hp'',hp);');
 d:=replace(d, E'for j in 1..hits loop\n     victim:=enemy_board->n;', E'for j in 1..hits loop\n     tn:=n;\n     if cid=''double'' then tn:=n+case when (who=0 and j=1) or (who=1 and j=2) then -1 else 1 end; end if;\n     if tn<0 or tn>3 then continue; end if;\n     victim:=enemy_board->tn;');
 d:=replace(d, 'enemy_board:=jsonb_set(enemy_board,array[n::text]', 'enemy_board:=jsonb_set(enemy_board,array[tn::text]');
 d:=replace(d, 'foe:=jsonb_set(foe,''{energy}'',''3''::jsonb)', 'foe:=jsonb_set(foe,''{energy}'',''2''::jsonb)');
 d:=replace(d, '"energy":3', '"energy":2');
 j:=replace(j, '''hp'',9,''energy'',3', '''hp'',9,''energy'',2');
 execute d; execute j;
end $$;
