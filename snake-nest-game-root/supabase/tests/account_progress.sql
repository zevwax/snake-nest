-- Run after the account progress migration in an isolated test environment.
begin;
insert into auth.users(id,email) values
  ('613cfd0b-b7f2-4a16-9f1f-1d9a9dcf0c1f','progress-a@example.invalid'),
  ('9d6ba76a-458b-49a0-9a69-ea90bf94d4b3','progress-b@example.invalid');
set local role authenticated;
select set_config('request.jwt.claim.sub','613cfd0b-b7f2-4a16-9f1f-1d9a9dcf0c1f',true);
do $$ begin
  if public.snake_nest_progress_load()->>'revision' <> '0' then raise exception 'initial revision'; end if;
  if public.snake_nest_progress_save(0, '{"foils":["alpha"]}'::jsonb)->>'ok' <> 'true' then raise exception 'save failed'; end if;
  if public.snake_nest_progress_save(0, '{}'::jsonb)->>'ok' <> 'false' then raise exception 'stale save accepted'; end if;
  if public.snake_nest_progress_load()->'state'->'foils'->>0 <> 'alpha' then raise exception 'stale save overwrote progress'; end if;
end $$;
select set_config('request.jwt.claim.sub','9d6ba76a-458b-49a0-9a69-ea90bf94d4b3',true);
do $$ begin
  if public.snake_nest_progress_load()->>'revision' <> '0' then raise exception 'accounts not isolated'; end if;
  if public.snake_nest_progress_save(0, '{"foils":["snake"]}'::jsonb)->>'ok' <> 'true' then raise exception 'second save failed'; end if;
end $$;
rollback;
