require 'app/build_id.rb'
require 'app/boot_marker.rb'

SnakeNestBoot.begin_boot "SNAKE NEST BOOT 1/5 app/main.rb started (#{SnakeNestBuild::ID})"

require 'app/localization.rb'
require 'app/hue_assets.rb'
require 'app/background_camera.rb'
require 'app/hue_shift.rb'
require 'app/text_editor.rb'
require 'app/ui_checkbox.rb'
require 'app/release.rb'
require 'app/playtime.rb'
require 'app/voucher_top.rb'
require 'app/account.rb'
require 'app/progress_codec.rb'
require 'app/progress_cloud.rb'
require 'app/sessions.rb'
require 'app/device.rb'
require 'app/error_notice.rb'
require 'app/battle_ui.rb'
require 'app/hacker_tooltip.rb'
require 'app/glossary.rb'
require 'app/next_box.rb'
require 'app/ranks.rb'
require 'app/enemy_ai.rb'
require 'app/resource_cards.rb'
require 'app/breadcrumbs.rb'
require 'app/display.rb'
require 'app/battle_fx.rb'
require 'app/board_exit.rb'
require 'app/battle_opening.rb'
require 'app/blood.rb'
require 'app/campfire.rb'
require 'app/map_pawn.rb'
require 'app/map_screen.rb'
require 'app/crash_panel.rb'
require 'app/engine_guard.rb'

SnakeNestBoot.mark "SNAKE NEST BOOT 2/5 helper modules loaded (#{SnakeNestBuild::ID})"

require 'app/main_part1.rb'
require 'app/main_part2.rb'
require 'app/main_part3.rb'

SnakeNestBoot.mark "SNAKE NEST BOOT 3/5 module Main parts loaded (#{SnakeNestBuild::ID})"

# Snake Nest: an intentionally small, self-contained offline prototype.
# The game uses DragonRuby's full 1280x720 logical canvas.
module Main
  include SnakeNestLocalization
  include SnakeNestHue
  include SnakeNestTextEditor
  include SnakeNestUiCheckbox
  include SnakeNestRelease
  include SnakeNestPlaytime
  include SnakeNestVoucherTop
  include SnakeNestAccount
  include SnakeNestProgressCodec
  include SnakeNestProgressCloud
  include SnakeNestSessions
  include SnakeNestDevice
  include SnakeNestErrorNotice
  include SnakeNestBattleUI
  include SnakeNestHackerTooltip
  include SnakeNestGlossary
  include SnakeNestNextBox
  include SnakeNestRanks
  include SnakeNestEnemyAI
  include SnakeNestResourceCards
  include SnakeNestBreadcrumbs
  include SnakeNestDisplay
  include SnakeNestBattleFx
  include SnakeNestBoardExit
  include SnakeNestBattleOpening
  include SnakeNestBlood
  include SnakeNestCampfire
  include SnakeNestMapPawn
  include SnakeNestMapScreen
  include SnakeNestCrashPanel
  include SnakeNestEngineGuard
end


SnakeNestBoot.mark "SNAKE NEST BOOT 4/5 module Main assembled (#{SnakeNestBuild::ID})"

Main::CARDS['glitch_hacker'] = { name: 'HACKER', atk: 1, hp: 999, cost: 0, sigil: 'GLITCH' }

SnakeNestBoot.mark "SNAKE NEST BOOT 5/5 ready, v#{SnakeNestRelease::CLIENT_VERSION} (#{SnakeNestBuild::ID})"
SnakeNestBoot.mark SnakeNestBoot.number_report

