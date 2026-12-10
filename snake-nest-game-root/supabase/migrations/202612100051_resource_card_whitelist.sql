-- Restrict new online decks to the resource-backed playable voucher cards.
do $$
declare d text;
  old_list text := '''snake'',''double'',''alpha'',''poison'',''siren'',''armor'',''cobra'',''flyer'',''masochist'',''anteater'',''moon'',''glitch_hacker''';
  new_list text := '''snake'',''double'',''alpha'',''siren'',''flyer'',''glitch_hacker''';
begin
  select pg_get_functiondef('public.snake_nest_join_v5(jsonb,integer,bigint)'::regprocedure) into d;
  if position(old_list in d)=0 then raise exception 'Unexpected v5 deck whitelist'; end if;
  execute replace(d,old_list,new_list);
end $$;
