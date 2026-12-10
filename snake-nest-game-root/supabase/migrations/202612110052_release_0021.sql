-- The operator sets the online gate by hand ("V 0021"); release numbers only
-- change the build stamp and which client builds may start an online match.
update public.snake_nest_release set latest_version = 21 where singleton;
