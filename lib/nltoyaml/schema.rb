module NLtoYAML
  # The settings a request can set.
  class Schema
    Mention = Struct.new(:at, :stop, :settings)
    private_constant :Mention

    # @return [Array<Setting>]
    attr_reader :settings
    # @return [Array<String>] words skipped when looking for a value (see {NLtoYAML::FILLER})
    attr_reader :filler

    # @param settings [Array<Setting>]
    # @param filler [Array<String>]
    # @raise [Error] if there are no settings
    def initialize(settings, filler: FILLER)
      raise Error, "no settings defined" if settings.empty?

      @settings = settings
      @filler = filler
      settings.each do |s|
        check(s)
        s.compile(filler)
      end
      @owners = {}
      settings.each { |s| s.names.each { (@owners[NLtoYAML.normalize(_1)] ||= []) << s } }
      add_number_forms
      names = NLtoYAML.alternatives(@owners.keys.sort_by { -_1.length })
      @names = Regexp.new("(?<![\\w-])(?:#{names})(?![\\w-])", Regexp::IGNORECASE)
    end

    # @param key [String, Symbol]
    # @return [Setting, nil]
    def [](key) = settings.find { _1.key == key.to_s }

    # @return [Array<Setting>] the settings that take any text in quotes
    def quoted = settings.select(&:quoted?)

    # @private
    def mentions(text)
      return [] if @owners.empty?

      text.to_enum(:scan, @names).map do
        m = Regexp.last_match
        Mention.new(m.begin(0), m.end(0), @owners.fetch(NLtoYAML.normalize(m[0])))
      end
    end

    # Values that two settings both accept, which may need a question.
    #
    # @return [Array<Array(String, Setting, Setting)>]
    def shared_values
      settings.reject(&:quoted?).combination(2).flat_map do |a, b|
        (a.choices.map(&:downcase) & b.choices.map(&:downcase)).map { [_1, a, b] }
      end
    end

    private

    def check(s)
      links = s.only ? [s.owner.first, [s.owner.last]] : nil
      [links, *s.never&.to_a].compact.each { |key, values| check_link(s, key, values) }
      return if s.default.nil? || s.quoted?

      wrong = Array(s.default) - s.choices
      raise Error, "#{s.key}: the default #{wrong.join(", ")} isn't one of its values" if wrong.any?
    end

    # only: and never: name values of another setting.
    def check_link(s, key, values)
      other = self[key]
      raise Error, "#{s.key}: there's no setting #{key}" unless other

      wrong = values - other.choices
      raise Error, "#{s.key}: #{wrong.join(", ")} isn't a #{other.label}" if wrong.any?
    end

    # "zebras" names what "zebra" names, and "power" what "powers" names, unless that's
    # already the name of something else.
    def add_number_forms
      @owners.to_a.each do |name, owners|
        [NLtoYAML.singular(name), NLtoYAML.plural(name)].each { @owners[_1] ||= owners }
      end
    end
  end
end
