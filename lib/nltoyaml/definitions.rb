module NLtoYAML
  class Definitions
    CALLED = /\A(?:the\s+)?(.+?)\s+(?:is|are|can|may)\s+also\s+(?:be\s+)?(?:called|known\s+as|named)\s+(.+)\z/i
    CHOICE = /\A(?:the\s+)?(.+?)\s+(?:(?:can|could|may|must|should|will)\s+(?:also\s+)?be
                                   |is\s+(?:one\s+of|either))\s+(.+)\z/ix
    MEANS = /\A(.+?)\s+(?:also\s+)?(?:means?|stands?\s+for)\s+(.+)\z/i
    SHADES = /\b(?:shades?|tints?)\b/i
    FREE_TEXT = /\bquot(?:es?|ed)\b|\Aany(?:thing|\s+text)\b/i

    Problem = Struct.new(:sentence, :message)

    attr_reader :problems

    def self.load(path)
      definitions = new(File.read(path, encoding: "UTF-8"))
      return definitions.schema if definitions.problems.empty?

      raise Error, definitions.problems.map { "#{_1.sentence} (#{_1.message})" }.join("\n")
    end

    def initialize(markdown)
      @settings = {}
      typed = Markdown.sentences(markdown).flat_map { clauses(_1) }.map { classify(_1) }
      messages = {}
      %i[choice called means shades].each do |pass|
        add_head_nouns if pass == :called
        typed.each_with_index { |(sentence, type, m), i| messages[i] = send(type, m, sentence) if type == pass }
      end
      @problems = typed.each_with_index.filter_map do |(sentence, type, _), i|
        message = type ? messages[i] : %(not understood, try something like "The colour can be green or red.")
        Problem.new(sentence, message) if message
      end
    end

    def schema
      raise Error, "no settings defined" if @settings.empty?

      Schema.new(@settings.values)
    end

    private

    def clauses(sentence)
      text = sentence.sub(/[.!?]+\z/, "")
      [/\s*;\s*/, /,\s*and\s+/i, /,\s+/, /\s+and\s+/i].each do |separator|
        text.to_enum(:scan, separator).each do
          m = Regexp.last_match
          left = text[0...m.begin(0)]
          right = text[m.end(0)..]
          return [left, *clauses(right)] if definition?(left) && definition?(right)
        end
      end
      [sentence]
    end

    def definition?(text)
      _, type, m = classify(text)
      case type
      when :choice, :called then !m[1].match?(/[,;]/)
      when :means then !text.include?(";") && !m[2].match?(/\b(?:means?|stands?\s+for)\b/i)
      when :shades then text.match?(/\A\s*(?:shades?|tints?)\b/i)
      else false
      end
    end

    def classify(sentence)
      text = sentence.sub(/[.!?]+\z/, "")
      if (m = text.match(CALLED)) then [sentence, :called, m]
      elsif (m = text.match(CHOICE)) && !m[1].match?(SHADES) then [sentence, :choice, m]
      elsif (m = text.match(MEANS)) then [sentence, :means, m]
      elsif text.match?(SHADES) then [sentence, :shades, nil]
      else [sentence, nil, nil]
      end
    end

    def choice(m, _sentence)
      phrase = bare(m[1])
      s = find(m[1]) ||
          (@settings[phrase] = Setting.new(key: phrase.gsub(/[^\p{Word}]+/, "_"), phrase:, names: [phrase]))
      if m[2].match?(FREE_TEXT)
        return "#{s.phrase} already has values" if s.values.any?

        s.quoted = true
        return
      end
      return "#{s.phrase} takes any text in quotes" if s.quoted?

      items = list(m[2])
      s.qualifiers = true if items.reject! { _1.match?(SHADES) }
      return "no values given" if items.empty?

      items.filter_map { add_value(s, _1, _1) }.first
    end

    def called(m, _sentence)
      s = find(m[1]) or return %(don't know which setting "#{bare(m[1])}" is)
      s.names |= list(m[2]).map { bare(_1) }
      nil
    end

    def means(m, _sentence)
      if (s = find(m[2]))
        s.names |= list(m[1]).map { bare(_1) }
        return
      end
      value = bare(m[2])
      owners = @settings.values.select { _1.values.key?(value) }
      return %(don't know what "#{value}" is) if owners.empty?

      owners.flat_map { |o| list(m[1]).map { add_value(o, _1, o.values[value]) } }.compact.first
    end

    def shades(_m, sentence)
      found = @settings.values.select { |s| s.names.any? { mentions?(sentence, _1) } }
      found = found.select { mentions?(sentence, _1.phrase) } if found.size > 1
      return "say which setting the shades are for" unless found.size == 1
      return "#{found.first.phrase} takes any text in quotes, so it can't have shades" if found.first.quoted?

      found.first.qualifiers = true
      nil
    end

    def add_head_nouns
      @settings.each_value do |s|
        head = s.phrase.split.last
        s.names |= [head] if @settings.each_value.none? { |o| !o.equal?(s) && mentions?(o.phrase, head) }
      end
    end

    def find(text)
      name = bare(text)
      @settings.each_value.find { _1.phrase == name } ||
        @settings.each_value.select { _1.names.include?(name) }.then { _1.first if _1.size == 1 }
    end

    def add_value(s, word, value)
      key = NLtoYAML.normalize(word)
      return "empty value" if key.empty?
      return %("#{word}" already means #{s.values[key]}) if s.values.key?(key) && s.values[key] != value

      s.values[key] = value
      nil
    end

    def list(text)
      items = text.scan(/"[^"]*"|“[^”]*”|[^,"“]+/).flat_map do |part|
        part.match?(/\A["“]/) ? [part[1..-2]] : part.split(/\s+(?:and|or)\s+|\A\s*(?:and|or)\s+/i)
      end
      items.map { _1.strip.sub(/\A(?:the|an?|either|one\s+of)\s+/i, "") }.reject(&:empty?)
    end

    def bare(text) = NLtoYAML.normalize(text.to_s.delete("\"“”").sub(/\A\s*(?:the|an?)\s+/i, ""))

    def mentions?(text, name) = text.match?(/(?<![\w-])#{NLtoYAML.alternatives([name])}(?![\w-])/i)
  end
end
