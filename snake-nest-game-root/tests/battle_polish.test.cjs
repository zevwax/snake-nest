const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');

const root = path.join(__dirname, '..');
const appDir = path.join(root, 'mygame', 'app');
const read = (name) => fs.readFileSync(path.join(appDir, name), 'utf8');
// Main is split across main.rb and the main_part*.rb files (the engine compiles
// one module body per 256 symbols), so source greps look at the whole app.
const appSource = () => fs.readdirSync(appDir).filter((n) => n.endsWith('.rb')).map(read).join('\n');

test('hand layout reserves the final slot before a dealt card moves', () => {
  const main = appSource();
  const hand = main.slice(main.indexOf('def hand_card_x'), main.indexOf('def battle_table'));
  assert.match(hand, /pending\s*=\s*@animation && @animation\[:type\] == :draw \? 1 : 0/);
  assert.match(hand, /@animation_queue.*step\[:type\] == :draw/);
  assert.match(hand, /count \+= pending/);
  assert.match(main, /target_x = hand_card_x\(@hand\.length, @hand\.length\)/);
});

test('spent plates fly into the played lane and the burn hides its plates', () => {
  const fx = read('battle_fx.rb');
  assert.match(fx, /def render_plate_spend/);
  assert.match(fx, /battle_scale_destination\(enemy/);
  assert.match(fx, /event\[:energy\]/);
  const ui = read('battle_ui.rb');
  assert.match(ui, /next if burning_plates\?\(enemy\)/);
  const phases = read('battle_phases.rb');
  assert.match(phases, /def burning_plates\?/);
});

test('opposing cards flip clockwise on hover and hold over their tooltip', () => {
  const fx = read('battle_fx.rb');
  assert.match(fx, /def card_fx/);
  assert.match(fx, /def card_draw/);
  assert.match(fx, /draw_card_perspective\(name, x, y, w, h, tilt\[0\], tilt\[1\], tint, Math::PI \* flip\.to_f\)/);
  assert.match(fx, /@tip_rect/);
  const cards = read('resource_cards.rb');
  assert.match(cards, /@tip_rect = \[x, y - height, width, height\]/);
});

test('the NEW badge is a vertical animated column under the name plate', () => {
  const glossary = read('glossary.rb');
  const badge = glossary.slice(glossary.indexOf('def glossary_new_badge'), glossary.indexOf('def glossary_screen'));
  assert.match(badge, /VERTICAL_FONT/);
  assert.doesNotMatch(badge, /card_pixel_text/);
  assert.match(badge, /Math\.sin/);
  assert.match(badge, /x: 10, y: 15 \+ index \* 6 \+ lift/);
});

test('the hacker dies with a glitch instead of vanishing', () => {
  const tooltip = read('hacker_tooltip.rb');
  assert.match(tooltip, /def hacker_email_linked/);
  assert.match(tooltip, /glitch_death_start/);
  const fx = read('battle_fx.rb');
  assert.match(fx, /GLITCH_TICKS = 96/);
  assert.match(fx, /def render_glitch_death/);
  assert.match(fx, /nest_glitch_card/);
  const mainFiles = fs.readdirSync(appDir).filter((n) => /^main(_part\d+)?\.rb$/.test(n));
  for (const file of mainFiles) assert.doesNotMatch(read(file), /def hacker_email_linked/, `${file} keeps the method in the tooltip module`);
});

test('phase changes animate the highlight with the requested timing', () => {
  const phases = read('battle_phases.rb');
  assert.match(phases, /PHASE_DIM_IN_TICKS = 18/);
  assert.match(phases, /PHASE_DIM_HOLD_TICKS = 12/);
  assert.match(phases, /PHASE_SLIDE_TICKS = 30/);
  assert.match(phases, /PHASE_ANIM_TICKS = 90/);
  assert.match(phases, /def phase_highlight/);
  assert.match(phases, /highlight, dark = phase_highlight/);
});
