-- Keep the online release gate in sync with the V 0021 client.
update public.snake_nest_release set latest_version = 21 where singleton;
