module NLtoYAML
  class Schema
    Mention = Struct.new(:at, :stop, :settings)

    attr_reader :settings, :filler

    def initialize(settings, filler: FILLER)
      raise Error, "no settings defined" if settings.empty?

      @settings = settings
      @filler = filler
      settings.each { _1.compile(filler) }
      @owners = {}
      settings.each { |s| s.names.each { (@owners[NLtoYAML.normalize(_1)] ||= []) << s } }
      names = NLtoYAML.alternatives(@owners.keys.sort_by { -_1.length })
      @names = Regexp.new("(?<![\\w-])(?:#{names})(?![\\w-])", Regexp::IGNORECASE)
    end

    def [](key) = settings.find { _1.key == key.to_s }

    def quoted = settings.select(&:quoted?)

    def mentions(text)
      return [] if @owners.empty?

      text.to_enum(:scan, @names).map do
        m = Regexp.last_match
        Mention.new(m.begin(0), m.end(0), @owners.fetch(NLtoYAML.normalize(m[0])))
      end
    end

    def shared_values
      settings.reject(&:quoted?).combination(2).flat_map do |a, b|
        (a.choices.map(&:downcase) & b.choices.map(&:downcase)).map { [_1, a, b] }
      end
    end
  end
end
