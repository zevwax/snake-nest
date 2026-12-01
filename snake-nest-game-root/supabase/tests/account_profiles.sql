-- Run after the account profile migration; all test data is rolled back.
begin;
insert into auth.users (id, email) values
  ('0e44e138-cefb-45c1-9881-296f5a81ec81', 'profile-a@example.invalid'),
  ('3d486a08-6e9a-4d42-bc58-b18254f14f3b', 'profile-b@example.invalid');
do $$
begin
  if (select count(*) from public.snake_nest_profiles
      where id in ('0e44e138-cefb-45c1-9881-296f5a81ec81', '3d486a08-6e9a-4d42-bc58-b18254f14f3b')
        and username ~ '^snake_[a-z0-9_]{26}$') <> 2 then
    raise exception 'profiles were not generated';
  end if;
end $$;
set local role authenticated;
select set_config('request.jwt.claim.sub', '0e44e138-cefb-45c1-9881-296f5a81ec81', true);
do $$ begin
  if (select count(*) from public.snake_nest_profiles) <> 1 then
    raise exception 'profile visibility is not isolated';
  end if;
  update public.snake_nest_profiles set username = 'new_username' where id = '0e44e138-cefb-45c1-9881-296f5a81ec81';
  if not found then raise exception 'own username update failed'; end if;
  update public.snake_nest_profiles set username = 'stolen' where id = '3d486a08-6e9a-4d42-bc58-b18254f14f3b';
  if found then raise exception 'another user profile was updated'; end if;
end $$;
rollback;
