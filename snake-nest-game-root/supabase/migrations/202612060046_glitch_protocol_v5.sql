-- Protocol 5 isolates six-slot boards from legacy clients. Never deploy without
-- exercising this migration and all three v5 RPCs against a rollback fixture.
do $migration$
declare d text; needle text; replacement text;
begin
 select pg_get_functiondef('public.snake_nest_duel_side_impl(text,text,integer,integer)'::regprocedure) into d;
 d:=replace(d, 'FUNCTION public.snake_nest_duel_side_impl(', 'FUNCTION public.snake_nest_duel_glitch_impl(');
 needle:='lane<0 or lane>3';
 if position(needle in d)=0 then raise exception 'Unexpected lane checks'; end if;
 d:=replace(d,needle,'lane<0 or lane>5');
 needle:='if board->lane != ''null''::jsonb then return jsonb_build_object(''error'',''Lane occupied''); end if;';
 replacement:=$body$if lane>=4 and hand->>card_index<>'glitch_hacker' then return jsonb_build_object('error','Glitch required'); end if;
   if board->lane != 'null'::jsonb then return jsonb_build_object('error','Lane occupied'); end if;$body$;
 if position(needle in d)=0 then raise exception 'Unexpected occupied check'; end if; d:=replace(d,needle,replacement);
 needle:='cost:=case cid when ''mouse'' then 0';
 if position(needle in d)=0 then raise exception 'Unexpected costs'; end if; d:=replace(d,needle,'cost:=case cid when ''glitch_hacker'' then 0 when ''mouse'' then 0');
 needle:=E'for n in 0..3 loop\n    if who=1 then n:=3-n; end if;\n    unit:=board->n;';
 replacement:=E'for n in 0..5 loop\n    n:=case when who=0 then case n when 0 then 4 when 5 then 5 else n-1 end else case n when 0 then 5 when 5 then 4 else 4-n end end;\n    unit:=board->n;';
 if position(needle in d)=0 then raise exception 'Unexpected attack loop'; end if; d:=replace(d,needle,replacement);
 needle:=$body$if n>0 and board->(n-1)->>'id'='alpha' then bonus:=bonus+1; end if;
    if n<3 and board->(n+1)->>'id'='alpha' then bonus:=bonus+1; end if;$body$;
 replacement:=$body$if n in (0,4) and board->(case n when 0 then 4 else 0 end)->>'id'='alpha' then bonus:=bonus+1; end if;
    if n in (3,5) and board->(case n when 3 then 5 else 3 end)->>'id'='alpha' then bonus:=bonus+1; end if;
    if n between 1 and 3 and board->(n-1)->>'id'='alpha' then bonus:=bonus+1; end if;
    if n between 0 and 2 and board->(n+1)->>'id'='alpha' then bonus:=bonus+1; end if;$body$;
 if position(needle in d)=0 then raise exception 'Unexpected Alpha adjacency'; end if; d:=replace(d,needle,replacement);
 needle:='if tn<0 or tn>3 then continue; end if;';
 if position(needle in d)=0 then raise exception 'Unexpected attack bounds'; end if; d:=replace(d,needle,'if tn<0 or (tn>3 and n<4) then continue; end if;');
 needle:=$body$case when enemy_board->n->>'id'='cobra' then 1 else 0 end$body$;
 if position(needle in d)=0 then raise exception 'Unexpected weaken calculation'; end if;
 d:=replace(d,needle,$body$case when n<4 and enemy_board->n->>'id'='cobra' then 1 else 0 end$body$);
 needle:='victim:=enemy_board->tn;';
 if position(needle in d)=0 then raise exception 'Unexpected victim calculation'; end if; d:=replace(d,needle,'victim:=case when n>=4 then ''null''::jsonb else enemy_board->tn end;');
 -- Only the four original lanes count as empty for Moon Snake.
 needle:=$body$when 'moon' then (select count(*)::int from jsonb_array_elements(board) v where v = 'null'::jsonb)$body$;
 replacement:=$body$when 'moon' then (select count(*)::int from jsonb_array_elements(board) with ordinality a(v,i) where i<=4 and v = 'null'::jsonb)$body$;
 if position(needle in d)=0 then raise exception 'Unexpected Moon Snake'; end if; d:=replace(d,needle,replacement);
 execute d;
 revoke all on function public.snake_nest_duel_glitch_impl(text,text,integer,integer) from public,anon,authenticated,service_role;

 select pg_get_functiondef('public.snake_nest_hacker_reconcile(uuid,boolean)'::regprocedure) into d;
 needle:='m.match_protocol not in (3,4)';
 if position(needle in d)=0 then raise exception 'Unexpected hacker protocol'; end if;
 execute replace(d,needle,'m.match_protocol not in (3,4,5)');

 select pg_get_functiondef('public.snake_nest_join_v4(jsonb,integer,bigint)'::regprocedure) into d;
 d:=replace(d,'FUNCTION public.snake_nest_join_v4(', 'FUNCTION public.snake_nest_join_v5(');
 if position('match_protocol=4' in d)=0 or position('selected,4,uid' in d)=0 then raise exception 'Unexpected v4 join'; end if;
 d:=replace(replace(d,'match_protocol=4','match_protocol=5'),'selected,4,uid','selected,5,uid');
 needle:=$body$'flyer','masochist','anteater','moon'$body$;
 if position(needle in d)=0 then raise exception 'Unexpected deck validation'; end if;
 d:=replace(d,needle,$body$'flyer','masochist','anteater','moon','glitch_hacker'$body$);
 d:=replace(d,$body$'[null,null,null,null]'::jsonb$body$,$body$'[null,null,null,null,null,null]'::jsonb$body$);
 execute d;
 revoke all on function public.snake_nest_join_v5(jsonb,integer,bigint) from public,anon;
 grant execute on function public.snake_nest_join_v5(jsonb,integer,bigint) to authenticated;

 select pg_get_functiondef('public.snake_nest_duel_v4(text,integer,text,integer,integer,bigint)'::regprocedure) into d;
 d:=replace(d,'FUNCTION public.snake_nest_duel_v4(', 'FUNCTION public.snake_nest_duel_v5(');
 if position('match_protocol=4' in d)=0 or position('snake_nest_duel_side_impl' in d)=0 then raise exception 'Unexpected v4 duel'; end if;
 d:=replace(replace(d,'match_protocol=4','match_protocol=5'),'snake_nest_duel_side_impl','snake_nest_duel_glitch_impl');
 execute d;
 revoke all on function public.snake_nest_duel_v5(text,integer,text,integer,integer,bigint) from public,anon;
 grant execute on function public.snake_nest_duel_v5(text,integer,text,integer,integer,bigint) to authenticated;

 select pg_get_functiondef('public.snake_nest_history_v4(text,integer,bigint)'::regprocedure) into d;
 d:=replace(d,'FUNCTION public.snake_nest_history_v4(', 'FUNCTION public.snake_nest_history_v5(');
 if position('match_protocol=4' in d)=0 then raise exception 'Unexpected v4 history'; end if;
 execute replace(d,'match_protocol=4','match_protocol=5');
 revoke all on function public.snake_nest_history_v5(text,integer,bigint) from public,anon;
 grant execute on function public.snake_nest_history_v5(text,integer,bigint) to authenticated;
 select pg_get_functiondef('public.snake_nest_email_link_kills_hacker()'::regprocedure) into d;
 if position('match_protocol=3' in d)=0 then raise exception 'Unexpected Hacker email trigger'; end if;
 execute replace(d,'match_protocol=3','match_protocol in (3,4,5)');
 select pg_get_functiondef('public.snake_nest_duel_v2(text,integer,text,integer,integer)'::regprocedure) into d;
 if position('match_protocol=3' in d)=0 then raise exception 'Unexpected legacy duel isolation'; end if;
 execute replace(d,'match_protocol=3','match_protocol in (3,4,5)');
end $migration$;
