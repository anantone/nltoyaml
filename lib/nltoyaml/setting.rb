module NLtoYAML
  # One setting: its key, the names it goes by and the values it takes.
  class Setting
    Hit = Struct.new(:at, :stop, :value, :phrase, :qualified)
    private_constant :Hit

    # @return [String] the YAML key
    attr_reader :key
    # @return [String] the name used in messages, like "theme colour"
    attr_reader :phrase
    # @return [Hash{String => String}] each word accepted, mapped to the value it stands for
    attr_reader :values
    # @return [Array<String>] the names a request can use for it
    attr_accessor :names
    # @return [Boolean] true if shades like "light green" are read as the plain value
    attr_accessor :qualifiers
    # @return [Boolean] true if it takes a list of values instead of one
    attr_accessor :many
    # @return [String, Array<String>, nil] the value used when a request doesn't mention it
    attr_accessor :default
    # @return [Hash{String => String}, nil] the choice it belongs to, like `{"animal" => "dragon"}`:
    #   it's only set when that setting has that value
    attr_accessor :only
    # @return [Hash{String => Array<String>}, nil] values of other settings it can't go with, like
    #   `{"state" => ["leafless"]}`: leaves aren't set for a leafless tree
    attr_accessor :never
    # Set to true if it takes any text in quotes instead of values (see {#quoted?}).
    attr_writer :quoted

    # Takes the attributes above as keywords, plus say: a format string for {#describe}, with %s for the value.
    def initialize(key:, phrase:, names:, values: {}, quoted: false, qualifiers: false, say: nil, many: false,
                   default: nil, only: nil, never: nil)
      @key = key
      @phrase = phrase
      @names = names
      @values = values
      @quoted = quoted
      @qualifiers = qualifiers
      @say = say
      @many = many
      @default = default
      @only = only
      @never = never
    end

    # @return [Boolean] true if it takes any text in quotes instead of values
    def quoted? = @quoted

    # @return [Boolean] true if it takes a list of values
    def many? = @many

    # @return [Boolean] true if its name is a plural, like "leaves" or "powers"
    def plural? = NLtoYAML.singular(phrase) != phrase

    # @private
    # "is" or "are", to follow its name.
    def be = plural? ? "are" : "is"

    # @return [Array(String, String), nil] the key and value of the choice it belongs to
    def owner = @only&.first

    # @return [Array<String>] where it goes in the YAML: ["dragon", "tongue"] for the key "dragon.tongue"
    def path = key.split(".")

    # @return [String] its name in messages: "tongue", or "dragon's tongue" for one that belongs to a choice
    def label = @only ? "#{owner.last}'s #{phrase}" : phrase

    # @return [Array<String>] the distinct values
    def choices = @values.values.uniq

    # @return [String] the say: format string, or a default like "The theme colour will be %s."
    def say_template
      return @say if @say

      phrase = @phrase.gsub("%", "%%")
      quoted? ? "The #{phrase} will be “%s”." : "The #{phrase} will be %s."
    end

    # @param value [String, Array<String>]
    # @return [String] a sentence like "The theme colour will be green."
    def describe(value) = format(say_template, value.is_a?(Array) ? NLtoYAML.listing(value, "and") : value)

    # @private
    # The value as it goes in the YAML: a number when every value of the setting is one
    # (columns: 2), true or false when those are its values, and the text as it is otherwise.
    def typed(value)
      return value.map { typed(_1) } if value.is_a?(Array)

      found = type && send(type, value)
      found.nil? ? value : found
    end

    # @private
    def compile(filler)
      return self if quoted?

      check_values
      @default = Array(@default) if many? && !@default.nil?
      skip = (filler + names.flat_map(&:split)).uniq.map { Regexp.escape(_1) }.join("|")
      qualifier = qualifiers ? "(?<qualifier>(?<!['’])(?:(?!(?:#{skip})[\\s-])[[:word:]]+[\\s-]+)+?)??" : ""
      alts = NLtoYAML.alternatives(@values.keys.sort_by { -_1.length })
      @pattern = Regexp.new(NLtoYAML.whole("#{qualifier}(?<value>#{alts})"), Regexp::IGNORECASE)
      @whole = Regexp.new("\\A(?:#{@pattern.source})\\z", Regexp::IGNORECASE)
      @folded = @values.transform_keys { NLtoYAML.fold(_1) }
      self
    end

    # @private
    def find(text)
      return [] if quoted?

      text.to_enum(:scan, @pattern).filter_map do
        m = Regexp.last_match
        value = @folded[NLtoYAML.fold(m[:value])] or next
        Hit.new(m.begin(:value), m.end(0), value, m[0], qualifiers && !m[:qualifier].nil?)
      end
    end

    # @private
    def whole?(text) = !quoted? && text.match?(@whole)

    private

    # What the values are written as in the YAML, when it isn't text.
    def type = %i[number truth].find { |as| !quoted? && choices.all? { !send(as, _1).nil? } }

    # The number a word is when it's written the plain way, like 2, -3 or 1.5. It has to read back
    # as it's written: 3.10 would become 3.1 and 007 would become 7, so they stay text.
    def number(word)
      [Integer(word, 10, exception: false), Float(word, exception: false)].compact.find { _1.to_s == word }
    end

    def truth(word) = { "true" => true, "false" => false }[word.to_s.downcase]

    def check_values
      raise Error, "#{key} has no values" if @values.empty?
      return unless @values.any? { |word, value| NLtoYAML.normalize(word).empty? || value.to_s.empty? }

      raise Error, "#{key}: a value can't be empty"
    end
  end
end
