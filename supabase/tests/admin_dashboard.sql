-- Dedicated project only: temporary user and reporting changes are rolled back.
begin;
insert into auth.users(id,aud,role,email,created_at,updated_at) values ('8d81681d-ec44-4e9f-a857-c1cd80271a44','authenticated','authenticated','dashboard-test@example.invalid',now(),now());
do $$ declare r jsonb; n bigint; begin
 if has_function_privilege('anon','public.snake_nest_admin_snapshot()','execute') or has_function_privilege('authenticated','public.snake_nest_admin_snapshot()','execute') then raise exception 'admin data exposed'; end if;
 perform set_config('request.jwt.claim.sub','8d81681d-ec44-4e9f-a857-c1cd80271a44',true);
 perform public.snake_nest_playtime_report('daf6dad6-e45c-4271-abf4-a2caaf55e377',40);
 perform public.snake_nest_playtime_report('daf6dad6-e45c-4271-abf4-a2caaf55e377',40);
 perform public.snake_nest_playtime_report('daf6dad6-e45c-4271-abf4-a2caaf55e377',55);
 select seconds into n from public.snake_nest_playtime_daily where user_id='8d81681d-ec44-4e9f-a857-c1cd80271a44';
 if n<>55 then raise exception 'incorrect daily total %',n; end if;
 r:=public.snake_nest_admin_snapshot();
 if not (r->'users' @> '[{"id":"8d81681d-ec44-4e9f-a857-c1cd80271a44","playtime_seconds":55}]') then raise exception 'missing user'; end if;
end $$;
rollback;
