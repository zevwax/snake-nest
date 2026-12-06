-- Keep the online release gate in sync with the V 0018 client.
update public.snake_nest_release set latest_version = 18 where singleton;
