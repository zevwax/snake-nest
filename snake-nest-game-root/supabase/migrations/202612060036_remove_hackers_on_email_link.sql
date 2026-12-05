-- Finish linking and remove the victim's Hacker(s) in the same transaction.
-- The duel history trigger publishes each board change to both clients.
create function public.snake_nest_email_link_kills_hacker() returns trigger
language plpgsql security definer set search_path = '' as $$
declare m record;
begin
 if old.linked_email is null and new.linked_email is not null then
  for m in select id from public.snake_nest_matches where match_protocol=3 and status='playing' and (account1=new.id or account2=new.id) order by id loop
   perform public.snake_nest_hacker_reconcile(m.id,false);
  end loop;
 end if;
 return new;
end $$;
revoke all on function public.snake_nest_email_link_kills_hacker() from public,anon,authenticated,service_role;
create trigger snake_nest_email_link_kills_hacker after update of linked_email on public.snake_nest_profiles
for each row execute function public.snake_nest_email_link_kills_hacker();
