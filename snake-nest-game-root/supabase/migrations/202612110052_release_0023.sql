-- Keep the online release gate in sync with the V 0023 client.
update public.snake_nest_release set latest_version = 23 where singleton;
