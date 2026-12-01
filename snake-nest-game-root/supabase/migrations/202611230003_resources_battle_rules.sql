-- New matches start at 9 HP. Player 1 attacks ascending server lanes and
-- player 2 descending: each sees their own row left-to-right in the client.
-- The opponent's hand/deck remain private; only counts and the discard top
-- are exposed for the documented battlefield layout.
do $$
declare definition text;
begin
 select pg_get_functiondef('public.snake_nest_duel(text,text,integer,integer)'::regprocedure) into definition;
 if position('"hp":8' in definition)=0 or position(E'for n in 0..3 loop\n    unit:=board->n;' in definition)=0 or
    position('''hand_count'',jsonb_array_length(foe->''hand'')' in definition)=0 then
   raise exception 'Expected duel definition not found';
 end if;
 definition := replace(definition, '"hp":8', '"hp":9');
 definition := replace(definition, E'for n in 0..3 loop\n    unit:=board->n;', E'for n in 0..3 loop\n    if who=1 then n:=3-n; end if;\n    unit:=board->n;');
 definition := replace(definition, '''hand_count'',jsonb_array_length(foe->''hand'')', '''hand_count'',jsonb_array_length(foe->''hand''),''deck_count'',jsonb_array_length(foe->''deck''),''energy'',foe->''energy'',''discard_top'',foe->''discard''->(jsonb_array_length(foe->''discard'')-1)');
 execute definition;
end $$;
