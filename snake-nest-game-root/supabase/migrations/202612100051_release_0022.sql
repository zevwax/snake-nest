-- Keep the online release gate in sync with the V 0022 client.
update public.snake_nest_release set latest_version = 22 where singleton;
