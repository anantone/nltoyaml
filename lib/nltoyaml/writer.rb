module NLtoYAML
  # Writes a schema as a ready settings file (.rb).
  module Writer
    HELPERS = <<~'RUBY'.freeze
      def words(list) = /(?<![\w-])(?:#{list.map { Regexp.escape(_1) }.join("|")})(?![\w-])/i
    RUBY
    SHADES = <<~'RUBY'.freeze
      def shaded(list) = /(?<![\w'’-])(?:(?!(?:#{FILLER.map { Regexp.escape(_1) }.join("|")})[\s-])\w+[\s-]+)+(?:#{list.map { Regexp.escape(_1) }.join("|")})(?![\w-])/i
    RUBY
    private_constant :HELPERS, :SHADES

    # @param schema [Schema]
    # @return [String] Ruby code that {SettingsFile.load} reads back as the same schema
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
      lines.concat(value_lines(s)) unless s.quoted?
      lines << "    only: #{hash_literal(s.only)}," if s.only
      lines << "    never: #{hash_literal(s.never)}," if s.never
      lines << "    default: #{s.default.inspect}," unless s.default.nil?
      lines << "    say: #{s.say_template.inspect}"
      (lines << "  }").join("\n")
    end

    def self.value_lines(s)
      lines = ["    values: words(#{list(s.choices)}),"]
      synonyms = s.values.reject { |word, value| word == NLtoYAML.normalize(value) }
      lines << "    synonyms: #{hash_literal(synonyms)}," if synonyms.any?
      lines << "    shades: shaded(#{list(s.choices)})," if s.qualifiers
      lines << "    many: true," if s.many?
      lines
    end

    # The same on every Ruby: Hash#inspect writes "=>" with spaces only from Ruby 3.4.
    def self.hash_literal(pairs) = "{#{pairs.map { |key, value| "#{key.inspect} => #{value.inspect}" }.join(", ")}}"

    def self.list(items) = items.all? { _1.match?(/\A\w+\z/) } ? "%w[#{items.join(" ")}]" : items.inspect

    # Names come from the definitions file, so anything but plain words goes through inspect:
    # inside %w[...] a "]" would end the literal and turn the rest of the name into code.
    def self.words_literal(words)
      return "%w[#{wrap(words).join("\n            ")}]" if words.all? { _1.match?(/\A\w+\z/) }

      "[\n  #{wrap(words.map { "#{_1.inspect}," }).join("\n  ")}\n]"
    end

    def self.wrap(words, width = 88)
      words.each_with_object([]) do |word, lines|
        lines.last && lines.last.size + word.size < width ? lines.last << " #{word}" : lines << word.dup
      end
    end

    private_class_method :entry, :value_lines, :hash_literal, :list, :words_literal, :wrap
  end
end
