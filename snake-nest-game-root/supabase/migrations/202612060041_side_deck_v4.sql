-- Isolate the side-deck rules from already running v3 clients and matches.
-- Clone the audited v3 routines, preserving active-account lease enforcement.
do $migration$
declare d text; old text; new text;
begin
 select pg_get_functiondef('public.snake_nest_duel_impl(text,text,integer,integer)'::regprocedure) into d;
 d:=replace(d,'FUNCTION public.snake_nest_duel_impl(', 'FUNCTION public.snake_nest_duel_side_impl(');
 old:='me:=jsonb_set(me,''{hand}'',hand-card_index); me:=jsonb_set(me,''{energy}'',to_jsonb((me->>''energy'')::int+1));';
 new:='me:=jsonb_set(me,''{hand}'',hand-card_index); me:=jsonb_set(me,''{energy}'',to_jsonb((me->>''energy'')::int+case when hand->>card_index=''mouse'' then 2 else 1 end));';
 if position(old in d)=0 then raise exception 'Unexpected discard rules'; end if; d:=replace(d,old,new);
 old:='cost:=case cid when ''snake'''; new:='cost:=case cid when ''mouse'' then 0 when ''snake''';
 if position(old in d)=0 then raise exception 'Unexpected cost rules'; end if; d:=replace(d,old,new);
 old:='hp:=1+floor(random()*6)::int; unit:='; new:='hp:=case when cid=''mouse'' then 1 else 1+floor(random()*6)::int end; unit:=';
 if position(old in d)=0 then raise exception 'Unexpected health rules'; end if; d:=replace(d,old,new);
 old:='when ''masochist'' then greatest'; new:='when ''mouse'' then 0 when ''masochist'' then greatest';
 if position(old in d)=0 then raise exception 'Unexpected attack rules'; end if; d:=replace(d,old,new);
 old:=E'  else\n   for n in 0..3 loop';
 new:=$body$  else
   -- The drag chooses a deck exactly once, before attacks even if lethal.
   if lane is null or lane not in (0,1) then return jsonb_build_object('error','Choose a deck'); end if;
   if lane=0 then
    deck:=me->'deck';
    if jsonb_array_length(deck)=0 then return jsonb_build_object('error','Deck is empty'); end if;
    me:=jsonb_set(me,'{hand}',(me->'hand') || jsonb_build_array(deck->>0));
    me:=jsonb_set(me,'{deck}',deck-0);
   else
    me:=jsonb_set(me,'{hand}',(me->'hand') || jsonb_build_array('mouse'::text));
   end if;
   for n in 0..3 loop$body$;
 if position(old in d)=0 then raise exception 'Unexpected turn rules'; end if; d:=replace(d,old,new);
 old:=$body$    deck:=me->'deck';
    -- Draw for the player who just ended their turn, without recycling discard.
    if jsonb_array_length(deck)>0 then
     me:=jsonb_set(me,'{hand}',(me->'hand') || jsonb_build_array(deck->>0));
     me:=jsonb_set(me,'{deck}',deck-0);
    end if;$body$;
 if position(old in d)=0 then raise exception 'Unexpected legacy draw rules'; end if; d:=replace(d,old,''); execute d;
 revoke all on function public.snake_nest_duel_side_impl(text,text,integer,integer) from public,anon,authenticated,service_role;

 select pg_get_functiondef('public.snake_nest_hacker_reconcile(uuid,boolean)'::regprocedure) into d;
 old:='m.match_protocol<>3'; new:='m.match_protocol not in (3,4)';
 if position(old in d)=0 then raise exception 'Unexpected Hacker rules'; end if; execute replace(d,old,new);

 select pg_get_functiondef('public.snake_nest_join_v3(jsonb,integer,bigint)'::regprocedure) into d;
 d:=replace(d,'FUNCTION public.snake_nest_join_v3(', 'FUNCTION public.snake_nest_join_v4(');
 if position('match_protocol=3' in d)=0 or position('selected,3,uid' in d)=0 or position('snake_nest_require_active_account_lease' in d)=0 then raise exception 'Unexpected join rules'; end if;
 d:=replace(replace(d,'match_protocol=3','match_protocol=4'),'selected,3,uid','selected,4,uid'); execute d;
 revoke all on function public.snake_nest_join_v4(jsonb,integer,bigint) from public,anon;
 grant execute on function public.snake_nest_join_v4(jsonb,integer,bigint) to authenticated;

 select pg_get_functiondef('public.snake_nest_duel_v3(text,integer,text,integer,integer,bigint)'::regprocedure) into d;
 d:=replace(d,'FUNCTION public.snake_nest_duel_v3(', 'FUNCTION public.snake_nest_duel_v4(');
 if position('match_protocol=3' in d)=0 or position('snake_nest_require_active_account_lease' in d)=0 then raise exception 'Unexpected duel wrapper'; end if;
 d:=replace(d,'match_protocol=3','match_protocol=4');
 d:=replace(d,'''poll'',''play'',''end'',''leave'',''discard_hand'',''discard_board''', '''poll'',''play'',''end_main'',''end_side'',''leave'',''discard_hand'',''discard_board''');
 old:='result:=public.snake_nest_duel_impl(op,token,lane,card_index);';
 new:=$body$if op='end_main' then op:='end'; lane:=0;
 elsif op='end_side' then op:='end'; lane:=1; end if;
 result:=public.snake_nest_duel_side_impl(op,token,lane,card_index);$body$;
 if position(old in d)=0 or position('''end_main''' in d)=0 then raise exception 'Unexpected duel operation'; end if; d:=replace(d,old,new); execute d;
 revoke all on function public.snake_nest_duel_v4(text,integer,text,integer,integer,bigint) from public,anon;
 grant execute on function public.snake_nest_duel_v4(text,integer,text,integer,integer,bigint) to authenticated;

 select pg_get_functiondef('public.snake_nest_history_v2(text,integer,bigint)'::regprocedure) into d;
 d:=replace(d,'FUNCTION public.snake_nest_history_v2(', 'FUNCTION public.snake_nest_history_v4(');
 if position('match_protocol=3' in d)=0 or position('snake_nest_require_active_account_lease' in d)=0 then raise exception 'Unexpected history wrapper'; end if;
 d:=replace(d,'match_protocol=3','match_protocol=4'); execute d;
 revoke all on function public.snake_nest_history_v4(text,integer,bigint) from public,anon;
 grant execute on function public.snake_nest_history_v4(text,integer,bigint) to authenticated;
end $migration$;
