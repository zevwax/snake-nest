-- A waiter briefly locked by a poll must not be skipped, or two players could
-- end up in separate queues. The advisory lock serializes all joins.
do $$ declare definition text; begin
 select pg_get_functiondef('public.snake_nest_duel(text,text,integer,integer)'::regprocedure) into definition;
 if position('for update skip locked limit 1' in definition)=0 then raise exception 'Expected matchmaking lock not found'; end if;
 execute replace(definition, 'for update skip locked limit 1', 'for update limit 1');
end $$;
