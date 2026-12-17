begin;
do $$
declare first boolean; second boolean; other boolean;
begin
 delete from public.snake_nest_seen_ips where client_ip in ('192.0.2.10','192.0.2.11');
 select public.snake_nest_ip_seen('192.0.2.10') into first;
 if first then raise exception 'first launch reported as seen'; end if;
 select public.snake_nest_ip_seen('192.0.2.10') into second;
 if not second then raise exception 'second launch reported as new'; end if;
 select public.snake_nest_ip_seen('192.0.2.11') into other;
 if other then raise exception 'neighbour reported as seen'; end if;
 if (select launches from public.snake_nest_seen_ips where client_ip='192.0.2.10') <> 2 then
   raise exception 'launch counter wrong';
 end if;
 begin
   perform public.snake_nest_ip_seen('192.0.2.0/24');
   raise exception 'network address accepted';
 exception when others then
   if sqlerrm <> 'invalid address' then raise; end if;
 end;
end $$;
rollback;
