-- The client displays and sends the same version. Existing clients become
-- outdated for online operations when this migration is applied.
update public.snake_nest_release set latest_version = 17 where singleton;
