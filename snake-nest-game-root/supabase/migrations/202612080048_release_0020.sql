-- Keep the online release gate in sync with the V 0020 client.
update public.snake_nest_release set latest_version = 20 where singleton;
