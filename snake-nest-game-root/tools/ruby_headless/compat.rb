# mruby strings are byte oriented: String#[] counts bytes there while CRuby
# counts characters. Re-state the helpers that depend on it, and give the text
# editor the empty input it expects from the engine.
module Main
  def editor_chars(text)
    bytes = text.to_s.bytes
    result = []
    i = 0
    while i < bytes.length
      lead = bytes[i]
      count = if lead < 128 then 1
              elsif lead >= 194 && lead <= 223 then 2
              elsif lead >= 224 && lead <= 239 then 3
              elsif lead >= 240 && lead <= 244 then 4
              else 0
              end
      valid = count > 0 && i + count <= bytes.length
      if valid && count > 1
        (1...count).each { |n| valid = false unless bytes[i + n] >= 128 && bytes[i + n] <= 191 }
      end
      if valid
        result << bytes[i, count].pack('C*').force_encoding('UTF-8')
        i += count
      else
        i += 1
      end
    end
    result
  end
end
