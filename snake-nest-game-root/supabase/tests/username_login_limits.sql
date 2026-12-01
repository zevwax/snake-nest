begin;
do $$
declare i integer;
begin
  if has_function_privilege('anon', 'public.snake_nest_reserve_login(text)', 'execute') or
     has_function_privilege('authenticated', 'public.snake_nest_reserve_login(text)', 'execute') then
    raise exception 'login limiter must be service-only';
  end if;
  for i in 1..10 loop
    if not public.snake_nest_reserve_login('snake_limit_test') then raise exception 'blocked too soon'; end if;
  end loop;
  if public.snake_nest_reserve_login('snake_limit_test') then raise exception 'eleventh request was not blocked'; end if;
  if not public.snake_nest_reserve_login('snake_other_test') then raise exception 'names must have independent budgets'; end if;
  if public.snake_nest_reserve_login('INVALID!') then raise exception 'invalid name accepted'; end if;
end $$;
rollback;
