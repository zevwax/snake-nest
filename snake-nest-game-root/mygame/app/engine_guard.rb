# DragonRuby's auto test runner (GTK::Runtime#tick_auto_test) compiles every
# mygame/tests/*tests.rb file on the sixtieth frame, even in a normal run. The
# game's Ruby suite is far past that compiler's limits, and a leftover copy of
# the old file in a folder that was extracted over an older build kills the
# game with "codegen error" a second after the window opens. The suite is run
# by tools/ruby_headless instead, so the runner is switched off here.
#
# To give the engine's own auto runner back, delete the call to
# disable_engine_auto_test in Main#setup and rename mygame/tests/game_suite.rb
# to *tests.rb again (it will then have to be split into smaller files).
module SnakeNestEngineGuard
  def disable_engine_auto_test
    return if @engine_auto_test_off
    @engine_auto_test_off = true
    GTK::Runtime.class_eval do
      def tick_auto_test
        nil
      end
    end
  rescue Exception
    nil
  end
end
