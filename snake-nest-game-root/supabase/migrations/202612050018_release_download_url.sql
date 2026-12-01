-- Configure the update banner without changing the released version.
update public.snake_nest_release set download_url = 'https://www.snake-nest.zevwax.com/' where singleton;
