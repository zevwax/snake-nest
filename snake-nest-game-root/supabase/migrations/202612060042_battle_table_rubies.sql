-- v4 players start each duel with zero run rubies; their public usernames are
-- part of the match state and visible to both participants in event history.
do $$
declare d text; old text; new text;
begin
 select pg_get_functiondef('public.snake_nest_join_v4(jsonb,integer,bigint)'::regprocedure) into d;
 old:='update public.snake_nest_matches set p2=pg_catalog.md5(secret),last2=now(),status=''playing'',state=s,account2=uid,account2_prior_battles=prior_battles where id=m.id;';
 new:=$body$s:=jsonb_set(s,'{players,0,username}',to_jsonb(coalesce((select username from public.snake_nest_profiles where id=m.account1),'PLAYER')));
 s:=jsonb_set(s,'{players,1,username}',to_jsonb(coalesce((select username from public.snake_nest_profiles where id=uid),'PLAYER')));
 s:=jsonb_set(s,'{players,0,rubies}','0'::jsonb); s:=jsonb_set(s,'{players,1,rubies}','0'::jsonb);
 update public.snake_nest_matches set p2=pg_catalog.md5(secret),last2=now(),status='playing',state=s,account2=uid,account2_prior_battles=prior_battles where id=m.id;$body$;
 if position(old in d)=0 then raise exception 'Unexpected v4 join'; end if; execute replace(d,old,new);
 select pg_get_functiondef('public.snake_nest_duel_side_impl(text,text,integer,integer)'::regprocedure) into d;
 old:='foe:=jsonb_set(foe,''{hp}'',to_jsonb((foe->>''hp'')::int-attack_value));';
 new:=$body$me:=jsonb_set(me,'{rubies}',to_jsonb(coalesce((me->>'rubies')::int,0)+greatest(0,attack_value-greatest(0,(foe->>'hp')::int))));
      foe:=jsonb_set(foe,'{hp}',to_jsonb((foe->>'hp')::int-attack_value));$body$;
 if position(old in d)=0 then raise exception 'Unexpected v4 damage'; end if; execute replace(d,old,new);
end $$;

-- Existing event views expose only public match state; never expose hidden hands.
create or replace function public.snake_nest_event_view(s jsonb, who integer, game_status text) returns jsonb language sql immutable set search_path=public,pg_temp as $$
 select case when s is null then null else jsonb_build_object('status',game_status,'player',who,'turn',(s->>'turn')::int,'round',(s->>'round')::int,'winner',s->'winner','me',s->'players'->who,'enemy',jsonb_build_object('hp',s->'players'->(1-who)->'hp','board',s->'players'->(1-who)->'board','hand_count',jsonb_array_length(s->'players'->(1-who)->'hand'),'deck_count',jsonb_array_length(s->'players'->(1-who)->'deck'),'energy',s->'players'->(1-who)->'energy','discard_top',(s->'players'->(1-who)->'discard')->(jsonb_array_length(s->'players'->(1-who)->'discard')-1),'username',s->'players'->(1-who)->'username','rubies',s->'players'->(1-who)->'rubies')) end
$$;
