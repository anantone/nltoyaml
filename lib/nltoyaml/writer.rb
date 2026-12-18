module NLtoYAML
  module Writer
    HELPERS = <<~'RUBY'.freeze
      def words(list) = /(?<![\w-])(?:#{list.map { Regexp.escape(_1) }.join("|")})(?![\w-])/i
    RUBY
    SHADES = <<~'RUBY'.freeze
      def shaded(list) = /(?<![\w'’-])(?:(?!(?:#{FILLER.map { Regexp.escape(_1) }.join("|")})[\s-])\w+[\s-]+)+(?:#{list.map { Regexp.escape(_1) }.join("|")})(?![\w-])/i
    RUBY

    def self.ruby(schema)
      code = +HELPERS
      if schema.settings.any?(&:qualifiers)
        filler = (schema.filler + schema.settings.select(&:qualifiers).flat_map { _1.names.flat_map(&:split) }).uniq
        code << SHADES << "\nFILLER = " << words_literal(filler) << "\n"
      end
      code << "\nSETTINGS = {\n" << schema.settings.map { entry(_1) }.join(",\n") << "\n}\n"
    end

    def self.entry(s)
      lines = ["  #{s.key.inspect} => {", "    names: words(#{list(s.names)}),"]
      unless s.quoted?
        lines << "    values: words(#{list(s.choices)}),"
        synonyms = s.values.reject { |word, value| word == NLtoYAML.normalize(value) }
        lines << "    synonyms: #{synonyms.inspect}," if synonyms.any?
        lines << "    shades: shaded(#{list(s.choices)})," if s.qualifiers
      end
      lines << "    say: #{s.say_template.inspect}"
      (lines << "  }").join("\n")
    end

    def self.list(items) = items.all? { _1.match?(/\A\w+\z/) } ? "%w[#{items.join(" ")}]" : items.inspect

    # Names come from the definitions file, so anything but plain words goes through inspect:
    # inside %w[...] a "]" would end the literal and the rest would run when the file is loaded.
    def self.words_literal(words)
      return "%w[#{wrap(words).join("\n            ")}]" if words.all? { _1.match?(/\A\w+\z/) }

      "[\n  #{wrap(words.map { "#{_1.inspect}," }).join("\n  ")}\n]"
    end

    def self.wrap(words, width = 88)
      words.each_with_object([]) do |word, lines|
        lines.last && lines.last.size + word.size < width ? lines.last << " #{word}" : lines << +word
      end
    end
  end
end
