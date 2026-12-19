module NLtoYAML
  # Writes a schema as a ready settings file (.rb).
  #
  # The file is valid Ruby, but nltoyaml only reads its values (see {SettingsFile}): `words`
  # keeps it valid, `shades: true` only counts by being there, and FILLER lists just the words
  # added to the built-in ones.
  module Writer
    HELPERS = <<~'RUBY'.freeze
      def words(list) = /(?<![\w-])(?:#{list.map { Regexp.escape(_1) }.join("|")})(?![\w-])/i
    RUBY
    private_constant :HELPERS

    # @param schema [Schema]
    # @return [String] Ruby code that {SettingsFile.load} reads back as the same schema
    def self.ruby(schema)
      code = +HELPERS
      extra = schema.filler - FILLER
      code << "\nFILLER = #{list(extra)}\n" if extra.any?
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
      lines << "    shades: true," if s.qualifiers
      lines << "    many: true," if s.many?
      lines
    end

    # The same on every Ruby: Hash#inspect writes "=>" with spaces only from Ruby 3.4.
    def self.hash_literal(pairs) = "{#{pairs.map { |key, value| "#{key.inspect} => #{value.inspect}" }.join(", ")}}"

    # Words come from the definitions, so anything but plain words goes through inspect: inside
    # %w[...] a "]" would end the list and turn the rest of the word into code.
    def self.list(items) = items.all? { _1.match?(/\A\w+\z/) } ? "%w[#{items.join(" ")}]" : items.inspect

    private_class_method :entry, :value_lines, :hash_literal, :list
  end
end
