# A crash must not take the window down with it: DragonRuby closes the game and
# prints the trace to a console most players never see. The frame is caught in
# main.rb and reported on screen with plain engine labels, so the message can be
# read and photographed even when the game's own font or sprite code is what
# broke.
module SnakeNestCrashPanel
  CRASH_TRACE_LINES = 10
  CRASH_WRAP = 92
  CRASH_ROWS = 22
  CRASH_FILE = 'snake_nest_crash.txt'

  def crash_capture(error)
    return if @crash
    trace = (error.backtrace || []).first(CRASH_TRACE_LINES)
    @crash = { title: error.class.to_s, message: error.message.to_s, trace: trace }
    stamp = crash_build_stamp
    puts "SNAKE NEST CRASH #{stamp}: #{@crash[:title]}: #{@crash[:message]}"
    trace.each { |line| puts "  #{line}" }
    begin
      DR.write_file(CRASH_FILE, "#{@crash[:title]}: #{@crash[:message]}\n" + trace.join("\n") +
        "\nbuild: #{stamp}\n" + SnakeNestBoot.number_report + "\n")
    rescue Exception
      nil
    end
  end

  # Which build died: a screenshot alone then says whether the fix was in it.
  # A packaged archive already carries the version in its id, so it is printed
  # once, never as "v27 v27 3f9a1c".
  def crash_build_stamp
    id = SnakeNestBuild::ID.to_s
    version = "v#{SnakeNestRelease::CLIENT_VERSION}"
    id.start_with?("#{version} ") ? id : "#{version} #{id}"
  end

  # The message is cut into consecutive chunks, so a long one (the engine's
  # method_missing text runs to a couple of hundred characters) does not push
  # the backtrace, the only part that names the line, off the panel.
  def crash_rows
    rows = []
    (["#{@crash[:title]}: #{@crash[:message]}"] + @crash[:trace]).each do |line|
      text = line.to_s.gsub("\n", ' ')
      rows << '' if text.empty?
      while text.length > CRASH_WRAP && rows.length < CRASH_ROWS
        rows << text[0, CRASH_WRAP]
        text = text[CRASH_WRAP..-1]
      end
      rows << text unless text.empty?
      break if rows.length >= CRASH_ROWS
    end
    rows
  end

  def crash_present
    return unless @crash && @args
    output = @args.outputs.primitives
    output << { x: 0, y: 0, w: 1280, h: 720, path: :solid, r: 0, g: 0, b: 0, a: 235 }
    output << { x: 40, y: 690, text: 'SNAKE NEST STOPPED THIS FRAME', size_enum: 3, r: 255, g: 90, b: 90 }
    output << { x: 40, y: 664, text: "BUILD #{crash_build_stamp}", size_enum: -2, r: 255, g: 200, b: 90 }
    crash_rows.each_with_index do |row, index|
      output << { x: 40, y: 640 - index * 20, text: row, size_enum: -2, r: 255, g: 110, b: 110 }
    end
  rescue Exception
    nil
  end
end
