require 'app/localization.rb'
require 'app/text_editor.rb'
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
require 'app/resource_cards.rb'
require 'app/breadcrumbs.rb'
require 'app/display.rb'
require 'app/battle_fx.rb'
require 'app/map_pawn.rb'
require 'app/map_screen.rb'
require 'app/crash_panel.rb'
require 'app/engine_guard.rb'
require 'app/main_part1.rb'
require 'app/main_part2.rb'
require 'app/main_part3.rb'

# Boot marker: it runs only if every file above compiled and loaded, so a log
# without this line means the game folder is an older build. grep for
# "SNAKE NEST BOOT" in mygame/app/main.rb to see which build a folder holds.
puts "SNAKE NEST BOOT v#{SnakeNestRelease::CLIENT_VERSION}: Main split across main.rb + main_part1-3.rb"


# Snake Nest: an intentionally small, self-contained offline prototype.
# The game uses DragonRuby's full 1280x720 logical canvas.
module Main
  include SnakeNestLocalization
  include SnakeNestTextEditor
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
  include SnakeNestResourceCards
  include SnakeNestBreadcrumbs
  include SnakeNestDisplay
  include SnakeNestBattleFx
  include SnakeNestMapPawn
  include SnakeNestMapScreen
  include SnakeNestCrashPanel
  include SnakeNestEngineGuard
end


Main::CARDS['glitch_hacker'] = { name: 'HACKER', atk: 1, hp: 999, cost: 0, sigil: 'GLITCH' }
