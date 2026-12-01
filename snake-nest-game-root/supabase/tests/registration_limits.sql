-- Run after the registration limit migration, in an isolated test environment.
begin;
-- Ignore any pre-existing reservations for this transactional test.
delete from public.snake_nest_registration_attempts;
do $$
begin
  if not public.snake_nest_reserve_registration('Test@example.invalid') then
    raise exception 'first reservation was denied';
  end if;
  if public.snake_nest_reserve_registration('test@example.invalid') then
    raise exception 'case-insensitive duplicate reservation was allowed';
  end if;
  if public.snake_nest_reserve_registration(null) then
    raise exception 'null email was allowed';
  end if;
  for i in 1..29 loop
    if not public.snake_nest_reserve_registration('test' || i || '@example.invalid') then
      raise exception 'reservation % was denied early', i;
    end if;
  end loop;
  if public.snake_nest_reserve_registration('over-budget@example.invalid') then
    raise exception 'daily budget was exceeded';
  end if;
end $$;
rollback;
