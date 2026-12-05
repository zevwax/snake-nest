-- Change rules only when no duel or live matchmaking is in progress.
-- The matchmaking advisory lock prevents a new match during this migration.
do $$
declare
  j text;
  d text;
  old_draw text := $old$foe:=jsonb_set(foe,'{energy}','2'::jsonb); deck:=foe->'deck'; discard:=foe->'discard';
    -- An empty deck stays empty; discard remains untouched.
    if jsonb_array_length(deck)>0 and jsonb_array_length(foe->'hand')<7 then foe:=jsonb_set(foe,'{hand}',(foe->'hand') || jsonb_build_array(deck->>0)); deck:=deck-0; end if;
    foe:=jsonb_set(foe,'{deck}',deck);$old$;
  new_draw text := $new$foe:=jsonb_set(foe,'{energy}','2'::jsonb);
    deck:=me->'deck';
    -- Draw for the player who just ended their turn, without recycling discard.
    if jsonb_array_length(deck)>0 then
     me:=jsonb_set(me,'{hand}',(me->'hand') || jsonb_build_array(deck->>0));
     me:=jsonb_set(me,'{deck}',deck-0);
    end if;$new$;
  old_legacy text := $old$"hand":["snake","double","alpha"],"deck":["snake","snake","snake","snake","snake"]$old$;
  new_legacy text := $new$"hand":["snake","double","alpha","snake"],"deck":["snake","snake","snake","snake"]$new$;
begin
  perform pg_advisory_xact_lock(70283912);
  if exists(select 1 from public.snake_nest_matches where status='playing' or (status='waiting' and last1>=now()-interval '30 seconds')) then
    raise exception 'Active Snake Nest matches exist; retry after they finish';
  end if;
  select pg_get_functiondef('public.snake_nest_join_impl(jsonb)'::regprocedure) into j;
  select pg_get_functiondef('public.snake_nest_duel_impl(text,text,integer,integer)'::regprocedure) into d;
  if (length(j)-length(replace(j,'ord<=3','')))/length('ord<=3') <> 2
    or (length(j)-length(replace(j,'ord>3','')))/length('ord>3') <> 2
    or (length(d)-length(replace(d,old_legacy,'')))/length(old_legacy) <> 2
    or (length(d)-length(replace(d,old_draw,'')))/length(old_draw) <> 1 then
    raise exception 'Unexpected Snake Nest online duel definitions';
  end if;
  j := replace(replace(j,'ord<=3','ord<=4'),'ord>3','ord>4');
  d := replace(replace(d,old_legacy,new_legacy),old_draw,new_draw);
  execute j;
  execute d;
end $$;
