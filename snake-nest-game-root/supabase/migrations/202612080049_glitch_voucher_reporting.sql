-- The email-link reward is a Glitch Hacker voucher. Accept its existing client
-- journal id while retaining every previous card and the idempotent primary key.
alter table public.snake_nest_voucher_events drop constraint snake_nest_voucher_events_card_id_check;
alter table public.snake_nest_voucher_events add constraint snake_nest_voucher_events_card_id_check
  check (card_id in ('snake','double','alpha','poison','siren','armor','cobra','flyer','masochist','anteater','moon','glitch_hacker'));
