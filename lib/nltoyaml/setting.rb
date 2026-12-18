module NLtoYAML
  class Setting
    Hit = Struct.new(:at, :stop, :value, :phrase, :qualified)

    attr_reader :key, :phrase, :values
    attr_accessor :names, :quoted, :qualifiers, :say

    def initialize(key:, phrase:, names:, values: {}, quoted: false, qualifiers: false, say: nil)
      @key = key
      @phrase = phrase
      @names = names
      @values = values
      @quoted = quoted
      @qualifiers = qualifiers
      @say = say
    end

    def quoted? = @quoted

    def choices = @values.values.uniq

    def say_template
      return @say if @say

      phrase = @phrase.gsub("%", "%%")
      quoted? ? "The #{phrase} will be “%s”." : "The #{phrase} will be %s."
    end

    def describe(value) = format(say_template, value)

    def compile(filler)
      return self if quoted?
      raise Error, "#{key} has no values" if @values.empty?

      skip = (filler + names.flat_map(&:split)).uniq.map { Regexp.escape(_1) }.join("|")
      qualifier = qualifiers ? "(?<qualifier>(?<!['’])(?:(?!(?:#{skip})[\\s-])\\w+[\\s-]+)+?)??" : ""
      alts = NLtoYAML.alternatives(@values.keys.sort_by { -_1.length })
      @pattern = Regexp.new("(?<![\\w-])#{qualifier}(?<value>#{alts})(?![\\w-])", Regexp::IGNORECASE)
      @whole = Regexp.new("\\A(?:#{@pattern.source})\\z", Regexp::IGNORECASE)
      self
    end

    def find(text)
      return [] if quoted?

      text.to_enum(:scan, @pattern).map do
        m = Regexp.last_match
        qualified = qualifiers && !m[:qualifier].nil?
        Hit.new(m.begin(:value), m.end(0), @values.fetch(NLtoYAML.normalize(m[:value])), m[0], qualified)
      end
    end

    def whole?(text) = !quoted? && text.match?(@whole)
  end
end
