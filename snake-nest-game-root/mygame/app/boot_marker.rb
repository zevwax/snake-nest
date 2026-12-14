# Boot checkpoints go to three places at once, because a dead boot leaves very
# little behind: the engine log (logs/hello-SDL.log), the console (a screenshot
# is enough), and a small file of their own (logs/snake_nest_boot.txt) that is
# rewritten on every launch. Nothing here may raise: a marker that fails would
# kill the boot it exists to explain.
module SnakeNestBoot
  LOG = 'logs/snake_nest_boot.txt'

  def self.begin_boot(text)
    write(text, true)
    announce(text)
  end

  def self.mark(text)
    write(text, false)
    announce(text)
  end

  # What the engine hands out for numbers, written once per launch: a report of
  # a stopped frame can then be read without guessing at types.
  def self.number_report
    even = begin
      2.even?
      'yes'
    rescue Exception
      'missing'
    end
    quotient = 0.5.to_i / 9
    "numbers tick=#{Kernel.tick_count.class} float_to_i=#{0.5.to_i.class} quotient=#{quotient.class} even=#{even}"
  end

  def self.announce(text)
    begin
      $gtk.log text
    rescue Exception
      nil
    end
    begin
      puts text
    rescue Exception
      nil
    end
    nil
  end

  def self.write(text, fresh)
    if fresh
      $gtk.write_file LOG, "#{text}\n"
    else
      $gtk.append_file_root LOG, "#{text}\n"
    end
    nil
  rescue Exception
    nil
  end
end
