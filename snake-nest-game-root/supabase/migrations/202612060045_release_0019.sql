-- Keep the online release gate in sync with the V 0019 client.
update public.snake_nest_release set latest_version = 19 where singleton;
