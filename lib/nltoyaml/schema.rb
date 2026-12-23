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

      twice = settings.map(&:key).tally.find { |_, count| count > 1 }
      raise Error, "two settings have the key #{twice.first}" if twice

      @settings = settings
      @filler = filler
      settings.each do |s|
        check(s)
        s.compile(filler)
      end
      @owners = {}
      settings.each { |s| s.names.each { (@owners[NLtoYAML.fold(_1)] ||= []) << s } }
      add_number_forms
      names = NLtoYAML.alternatives(@owners.keys.sort_by { -_1.length })
      @names = Regexp.new(NLtoYAML.whole(names), Regexp::IGNORECASE)
    end

    # @param key [String, Symbol]
    # @return [Setting, nil]
    def [](key) = settings.find { _1.key == key.to_s }

    # @return [Array<Setting>] the settings that take any text in quotes
    def quoted = settings.select(&:quoted?)

    # @private
    def mentions(text)
      return [] if @owners.empty?

      text.to_enum(:scan, @names).filter_map do
        m = Regexp.last_match
        owners = @owners[NLtoYAML.fold(m[0])] or next
        Mention.new(m.begin(0), m.end(0), owners)
      end
    end

    # @private
    # Mentions of the candidates by a word of their names that no other setting's names have, and
    # that isn't filler or a name of its own: "subject" for the subject prefix, but not "prefix".
    # Words in the places taken (a list of ranges) don't count.
    def partial_mentions(text, candidates, taken)
      candidates.filter_map do |s|
        m = own_words(s).lazy.filter_map { word_at(text, _1, taken) }.first
        Mention.new(m.begin(0), m.end(0), [s]) if m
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

    def own_words(setting)
      words = ->(s) { s.names.flat_map { NLtoYAML.fold(_1).split } }
      others = (settings - [setting]).flat_map(&words)
      (words.call(setting).uniq - others).reject { filler.include?(_1) || mentions(_1).any? }
    end

    # Where the word, or its singular or plural, is in the text outside the places taken.
    def word_at(text, word, taken)
      forms = NLtoYAML.alternatives([word, NLtoYAML.singular(word), NLtoYAML.plural(word)].uniq)
      text.to_enum(:scan, /#{NLtoYAML.whole(forms)}/i).map { Regexp.last_match }
          .find { |m| taken.none? { _1.cover?(m.begin(0)) } }
    end

    def check(s)
      raise Error, "#{s.key}: a name can't be empty" if s.names.any? { NLtoYAML.fold(_1).empty? }

      under = s.path[0..-2].each_index.map { s.path[0.._1].join(".") }.find { self[_1] }
      raise Error, "#{s.key}: #{under} is a setting, so nothing can go under it" if under

      check_links(s)
      check_default(s)
    end

    def check_default(s)
      raise Error, "#{s.key}: it takes one value, so its default can't be a list" if s.default.is_a?(Array) && !s.many?

      wrong = s.quoted? ? [] : Array(s.default) - s.choices
      raise Error, "#{s.key}: the default #{wrong.join(", ")} isn't one of its values" if wrong.any?
    end

    # only: and never: name values of another setting, and never: of one that takes a single value.
    def check_links(s)
      [s.only, s.never].compact.flat_map(&:to_a).each do |key, values|
        raise Error, "#{s.key}: only and never are about other settings, not about itself" if key == s.key

        other = self[key] or raise Error, "#{s.key}: there's no setting #{key}"
        wrong = Array(values) - other.choices
        raise Error, "#{s.key}: #{wrong.join(", ")} isn't a value of #{key}" if wrong.any?
      end
      many = s.never&.keys&.find { self[_1].many? }
      raise Error, "#{s.key}: #{many} takes several values, so a rule can't be about it" if many
    end

    # "zebras" names what "zebra" names, and "power" what "powers" names, unless that's
    # already the name of something else, a filler word ("use" for "uses") or a value of
    # another setting.
    def add_number_forms
      @owners.to_a.each do |name, owners|
        forms = [NLtoYAML.singular(name), NLtoYAML.plural(name)] - @filler
        forms.each { |form| @owners[form] ||= owners unless (settings - owners).any? { _1.whole?(form) } }
      end
    end
  end
end
