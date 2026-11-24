-- Do not pair old fixed-deck clients with selected-deck clients.
do $$ declare def text; begin
 select pg_get_functiondef('public.snake_nest_duel(text,text,integer,integer)'::regprocedure) into def;
 if position('where status = ''waiting'' order by created_at' in def)=0 then raise exception 'Unexpected legacy matchmaking function'; end if;
 def:=replace(def,'where status = ''waiting'' order by created_at','where status = ''waiting'' and selected_deck is null order by created_at');
 execute def;
end $$;
