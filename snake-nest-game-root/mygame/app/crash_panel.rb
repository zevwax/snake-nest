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
    puts "SNAKE NEST CRASH: #{@crash[:title]}: #{@crash[:message]}"
    trace.each { |line| puts "  #{line}" }
    begin
      DR.write_file(CRASH_FILE, "#{@crash[:title]}: #{@crash[:message]}\n" + trace.join("\n") + "\n")
    rescue Exception
      nil
    end
  end

  def crash_rows
    rows = []
    (["#{@crash[:title]}: #{@crash[:message]}"] + @crash[:trace]).each do |line|
      text = line.to_s.gsub("\n", ' ')
      if text.empty?
        rows << ''
      else
        rows << text[0, CRASH_WRAP] while text.length > CRASH_WRAP && rows.length < CRASH_ROWS
        rows << text
      end
      break if rows.length >= CRASH_ROWS
    end
    rows
  end

  def crash_present
    return unless @crash && @args
    output = @args.outputs.primitives
    output << { x: 0, y: 0, w: 1280, h: 720, path: :solid, r: 0, g: 0, b: 0, a: 235 }
    output << { x: 40, y: 690, text: 'SNAKE NEST STOPPED THIS FRAME', size_enum: 3, r: 255, g: 90, b: 90 }
    crash_rows.each_with_index do |row, index|
      output << { x: 40, y: 655 - index * 24, text: row, size_enum: -2, r: 255, g: 110, b: 110 }
    end
  rescue Exception
    nil
  end
end
