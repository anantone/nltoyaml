module NLtoYAML
  # The sentence patterns definitions are read with.
  module DefinitionForms
    CALLED = /\A(?:the\s+)?(?<subject>.+?)\s+(?:is|are|can|may)\s+also\s+(?:be\s+)?(?:called|known\s+as|named)\s+
              (?<names>.+)\z/ix
    # Words that say a setting takes several values. "Any" only does with "of": "any text" is something else.
    MANY = /several|some|many|one\s+or\s+(?:more|several)/i
    # After "is" or "are", the values follow "one of", "either" or words for several that end with "of".
    CHOICE = /\A(?:the\s+)?(?<subject>.+?)\s+
              (?:(?:can|could|may|must|should|will)\s+(?<also>also\s+)?(?:be|have)
                |(?:is|are)(?<also2>\s+also)?(?:\s+(?:one\s+of|either)|(?=\s+(?:#{MANY}|any(?:\s+number)?)\s+of\b)))
              \s*:?\s+(?<values>.+)\z/ix
    MEANS = /\A(.+?)\s+(?:also\s+)?(?:means?|stands?\s+for)\s+(.+)\z/i
    NEVER = /\A(?<subject>.+?)\s+(?:(?:does|do|can|may|must|should|will)\s*(?:not|n['’]t)|cannot|never)\s+
             (?:have|has|get)\s+(?:an?\s+|any\s+)?(?<what>.+)\z/ix
    HAS_NO = /\A(?<subject>.+?)\s+(?:has|have)\s+no\s+(?<what>.+)\z/i
    INLINE_DEFAULT = /\s*\((?:by\s+default|the\s+default|default)\)/i
    DEFAULT_FIRST = /\Aby\s+default,?\s+(?<subject>.+?)\s+(?:is|are|will\s+be)\s+(?<value>.+)\z/i
    DEFAULT_LAST = /\A(?<subject>.+?)\s+(?:is|are|will\s+be)\s+(?<value>.+?),?\s+by\s+default\z/i
    POSSESSIVE = /\A(?:the\s+|an?\s+)?(?<owner>.+?)(?:['’]s|s['’])\s+(?<name>.+)\z/i
    # The same words at the start of the values, unless they're a value themselves ("many or few").
    SEVERAL = /\A(?:(?:#{MANY})(?:\s+of)?|any\s+(?:number\s+)?of)\s*:?\s+(?!(?:and|or)\s)/i
    # A name before the values, as in "several powers: fire or air". The colon of a value like
    # 16:9 has no space after it.
    NAMED_LIST = /\A(?<name>[^:"“,()]+?)\s*:\s+(?<items>.+)\z/
    # A value that tries to say it's the default, in a way that isn't read.
    ODD_DEFAULT = /\bby\s+default\b|\bdefault\s*:|\(.*\bdefault\b|\bdefault\b.*\)/i
    PRONOUN = /\A(?:it|they|this|that)\z/i
    SHADES = /\b(?:shades?|tints?)\b/i
    FREE_TEXT = /\bquot(?:es?|ed)\b|\Aany(?:thing|\s+text)\b/i
    private_constant :MANY, :CALLED, :CHOICE, :MEANS, :NEVER, :HAS_NO, :INLINE_DEFAULT, :DEFAULT_FIRST,
                     :DEFAULT_LAST, :POSSESSIVE, :SEVERAL, :NAMED_LIST, :ODD_DEFAULT,
                     :PRONOUN, :SHADES, :FREE_TEXT
    # The kinds of sentences, in the order they're tried.
    FORMS = [[:called, [CALLED]], [:default, [DEFAULT_FIRST, DEFAULT_LAST]], [:never, [NEVER, HAS_NO]],
             [:choice, [CHOICE]], [:means, [MEANS]]].freeze
    private_constant :FORMS
  end
  private_constant :DefinitionForms

  # Reads settings defined in plain English, like "The colour can be green or red."
  #
  # A setting can belong to a choice of another one ("A dragon can have a forked tongue or a
  # normal tongue."), take a list of values ("A unicorn can have several powers: fire or air."),
  # and have a default ("By default, it is living.").
  class Definitions
    include DefinitionForms

    # A sentence that wasn't understood, and why.
    Problem = Struct.new(:sentence, :message)

    # @return [Array<Problem>] the sentences that weren't understood
    attr_reader :problems

    # Loads definitions from a Markdown file.
    #
    # @param path [String]
    # @return [Schema]
    # @raise [Error] if a definition isn't understood
    def self.load(path)
      definitions = new(NLtoYAML.read_file(path))
      return definitions.schema if definitions.problems.empty?

      raise Error, definitions.problems.map { "#{_1.sentence} (#{_1.message})" }.join("\n")
    end

    # @param markdown [String] the definitions; check {#problems} before using {#schema}
    def initialize(markdown)
      @settings = {}
      @origin = {}
      @touched = {}
      sentences = Markdown.sentences(markdown).map { _1.gsub(/[[:space:]]+/, " ") }
      typed = sentences.flat_map { clauses(_1) }.map { classify(_1) }
      messages = read_all(typed)
      @settings = @settings.sort_by { |key, _| @origin[key] }.to_h
      @problems = typed.each_with_index.filter_map do |(sentence, type, _), i|
        message = type ? messages[i] : %(not understood, try something like "The colour can be green or red.")
        Problem.new(sentence, message) if message
      end
    end

    # @return [Schema] the settings defined
    # @raise [Error] if nothing was defined
    def schema
      raise Error, "no settings defined" if @settings.empty?

      Schema.new(@settings.values)
    end

    private

    # Settings come first, then the ones that belong to their choices, then the rest.
    def read_all(typed)
      later = dependent(typed)
      messages = {}
      passes = [[:choice, false], [:choice, true], [:called], [:means], [:shades], [:default], [:never]]
      passes.each do |pass, second|
        add_head_nouns if pass == :called
        typed.each_with_index do |(sentence, type, m), i|
          next unless type == pass && (pass != :choice || later.include?(i) == second)

          @index = i
          messages[i] = send(type, m, sentence)
        end
      end
      messages
    end

    # The choice sentences to read in the second round: those about a value of another setting
    # ("A dragon can have …") or about something's part ("An animal's state …").
    def dependent(typed)
      choices = typed.each_with_index.select { |(_, type, _), _| type == :choice }
      values = choices.flat_map { |(_, _, m), _| list(value_text(m).first).map { NLtoYAML.singular(bare(_1)) } }
      choices.filter_map do |(_, _, m), i|
        subject = m[:subject].strip
        i if subject.match?(POSSESSIVE) || values.include?(NLtoYAML.singular(bare(subject)))
      end
    end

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
      when :choice then !m[:subject].match?(/[,;]/) && !m[:values].sub(SEVERAL, "").match?(/:\s/)
      when :called then !m[:subject].match?(/[,;]/)
      when :means then !text.include?(";") && !m[2].match?(/\b(?:means?|stands?\s+for)\b/i)
      when :shades then text.match?(/\A\s*(?:shades?|tints?)\b/i)
      else false
      end
    end

    def classify(sentence)
      text = sentence.sub(/[.!?]+\z/, "")
      FORMS.each do |type, patterns|
        m = patterns.lazy.filter_map { text.match(_1) }.first or next
        next if type == :choice && m[:subject].match?(SHADES)

        return [sentence, type, m]
      end
      [sentence, (:shades if text.match?(SHADES)), nil]
    end

    # The values part of a choice, whether it's a list, and the name given before a colon.
    def value_text(m)
      text = m[:values]
      many = text.match?(SEVERAL)
      text = text.sub(SEVERAL, "")
      named = text.match(NAMED_LIST)
      named ? [named[:items], many, named[:name]] : [text, many, nil]
    end

    def choice(m, _sentence)
      text, many, name = value_text(m)
      target = target(m[:subject], name, text)
      return target if target.is_a?(String)

      phrase, only, items = target
      s = @settings[key_for(phrase, only)] || create(phrase, only)
      @touched[@index] = s
      written = list(text)
      defaults = marked(text).filter_map { |item| (at = written.index(item)) && items[at] }
      fill(s, text, items, many, m[:also] || m[:also2]) || mark_default(s, defaults & s.choices)
    end

    # What a choice sentence is about: [phrase, only, items], or a message saying what's wrong.
    def target(subject, name, text)
      items = list(text)
      if (poss = subject.strip.match(POSSESSIVE))
        return under(poss[:owner], bare(poss[:name]), items, text)
      end
      if (s = resolve(subject)) then return [s.phrase, s.only, items]
      elsif !value_of(subject) then return [bare(subject), nil, items]
      end

      under(subject, name && bare(name), items, text)
    end

    # A setting that belongs to whatever owner names: a whole setting ("An animal's state") or
    # one of its values ("A dragon's tongue", "A dragon can have …").
    def under(owner, phrase, items, text)
      return [phrase, nil, items] if phrase && resolve(owner)

      found = value_of(owner)
      return about_thing(owner, phrase, items) if found.nil?
      return found if found.is_a?(String)

      setting, value = found
      phrase, items = head_noun(items, phrase) unless text.match?(/["“]/)
      return [phrase, { setting.key => value }, items] if phrase

      %("#{value}" is a value of #{setting.label}: say what these are, like "A #{value}'s … can be …")
    end

    # "A tree's leaves", when a tree is neither a setting nor a value: the settings are about a
    # tree, and leaves is one of them. Only one such thing is allowed, so a typo doesn't go unseen.
    def about_thing(owner, phrase, items)
      name = NLtoYAML.singular(bare(owner))
      return %(don't know what "#{bare(owner)}" is) unless phrase

      @thing ||= name
      return %(don't know what "#{bare(owner)}" is: the settings are about a #{@thing}) unless @thing == name

      [phrase, nil, items]
    end

    # "a forked tongue or a normal tongue" are values of a tongue: forked or normal.
    def head_noun(items, phrase)
      words = items.map(&:split)
      return [phrase, items] unless words.any? && words.all? { _1.size > 1 }

      heads = words.map { NLtoYAML.singular(_1.last.downcase) }.uniq
      return [phrase, items] unless heads.size == 1 && (phrase.nil? || NLtoYAML.singular(phrase) == heads.first)

      [phrase || NLtoYAML.normalize(words.first.last), words.map { _1[0..-2].join(" ") }]
    end

    def fill(s, text, items, many, also)
      return free_text(s) if text.match?(FREE_TEXT)
      return "#{s.label} takes any text in quotes" if s.quoted?
      return already_has_values(s) if s.values.any? && !also

      s.many ||= many
      s.qualifiers = true if items.reject! { _1.match?(SHADES) }
      return "no values given" if items.empty?

      odd = items.grep(ODD_DEFAULT).first
      odd ? odd_value(s, odd) : items.filter_map { add_value(s, _1, _1) }.first
    end

    def odd_value(s, item)
      %("#{item}" isn't read as a value. For a default, write "(by default)" right after its value, ) +
        %(or "By default, the #{s.phrase} is …")
    end

    # The values that "(by default)" follows become the default.
    def mark_default(s, defaults)
      return if defaults.empty? || s.quoted?
      return "only one of the values can be the default" if defaults.size > 1 && !s.many?

      s.default = s.many? ? defaults : defaults.first
      nil
    end

    def free_text(s)
      return "#{s.label} already has values" if s.values.any?

      s.quoted = true
      nil
    end

    def already_has_values(s)
      %(#{s.label} already has values (#{NLtoYAML.listing(s.choices)}). To add to them, say "can also be". ) +
        %(For another setting, give it a name, like "The #{s.phrase}'s size can be …".)
    end

    def create(phrase, only)
      key = key_for(phrase, only)
      @origin[key] = @index
      @settings[key] = Setting.new(key:, phrase:, names: [phrase], only:)
    end

    # "tongue" for a tongue that belongs to the choice dragon of animal goes under dragon:
    # "dragon.tongue".
    def key_for(phrase, only)
      return keyword(phrase) unless only

      owner_key, value = only.first
      (@settings[owner_key].path[0..-2] + [keyword(value), keyword(phrase)]).join(".")
    end

    def keyword(text) = text.gsub(/[^\p{Word}]+/, "_")

    def called(m, _sentence)
      s = resolve(m[:subject]) or return unknown(m[:subject])
      s.names |= list(m[:names]).map { bare(_1) }
      nil
    end

    def means(m, _sentence)
      if (s = resolve(m[2]))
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
      return "#{found.first.label} takes any text in quotes, so it can't have shades" if found.first.quoted?

      found.first.qualifiers = true
      nil
    end

    def default(m, _sentence)
      subject = m[:subject].strip
      s = subject.match?(PRONOUN) ? @touched.select { |i, _| i < @index }.max_by(&:first)&.last : resolve(subject)
      return unknown(subject) unless s

      value = default_value(s, m[:value])
      return %("#{bare(m[:value])}" isn't one of the #{s.label}'s values) if value.nil?

      s.default = value
      nil
    end

    # "A leafless tree does not have leaves.": leaves aren't set when the state is leafless.
    def never(m, _sentence)
      s = resolve(m[:what]) or return unknown(m[:what])
      found = value_in(m[:subject])
      return found if found.is_a?(String)
      return %(say which value doesn't have #{s.label}, like "A leafless tree has no leaves.") unless found

      owner, value = found
      return %("#{value}" is a #{s.label} itself) if owner.equal?(s)
      return "#{owner.label} takes several values, so a rule can't be about it" if owner.many?

      s.never ||= {}
      s.never[owner.key] = (s.never[owner.key] || []) | [value]
      nil
    end

    # The value a subject like "a leafless tree" names: the longest run of its words that's a value.
    def value_in(subject)
      words = bare(subject).split
      words.size.downto(1) do |size|
        words.each_cons(size) do |run|
          found = value_of(run.join(" "))
          return found if found
        end
      end
      nil
    end

    def default_value(s, text)
      return text.strip.delete_prefix('"').delete_suffix('"').delete_prefix("“").delete_suffix("”") if s.quoted?

      values = list(text).map { s.values[bare(_1)] }
      return if values.empty? || values.any?(&:nil?)

      s.many? ? values.uniq : (values.first if values.size == 1)
    end

    def add_head_nouns
      @settings.each_value do |s|
        head = s.phrase.split.last
        s.names |= [head] if @settings.each_value.none? { |o| !o.equal?(s) && mentions?(o.phrase, head) }
      end
    end

    def unknown(subject)
      name = NLtoYAML.singular(bare(subject))
      same = @settings.values.select { NLtoYAML.singular(_1.phrase) == name && _1.only }
      return %(don't know which setting "#{bare(subject)}" is) if same.size < 2

      %(#{NLtoYAML.listing(same.map(&:label), "and")} are both called "#{bare(subject)}": ) +
        %(say which, like "The #{same.first.label} …")
    end

    # The setting a text names: "the theme colour", "zebras", "a dragon's tongue".
    def resolve(text)
      text = text.to_s.strip
      if (poss = text.match(POSSESSIVE))
        whole = find(poss[:owner]) || NLtoYAML.singular(bare(poss[:owner])) == @thing
        return find(poss[:name]) { _1.only.nil? } if whole

        found = value_of(poss[:owner])
        return unless found.is_a?(Array)

        return find(poss[:name]) { _1.only == { found.first.key => found.last } }
      end
      find(text)
    end

    # The one setting with this name, singular or plural, among those the block accepts.
    def find(text, &fits)
      name = bare(text)
      pool = fits ? @settings.each_value.select(&fits) : @settings.values
      [name, NLtoYAML.singular(name), NLtoYAML.plural(name)].uniq.each do |n|
        by_phrase = pool.select { _1.phrase == n }
        by_phrase = pool.select { _1.names.include?(n) } if by_phrase.empty?
        return by_phrase.first if by_phrase.size == 1
      end
      nil
    end

    # The setting and value a word is a value of, singular or plural, or a message if it's a
    # value of several settings.
    def value_of(text)
      word = bare(text)
      found = @settings.each_value.filter_map do |s|
        value = s.values[word] || s.values[NLtoYAML.singular(word)]
        [s, value] if value
      end
      return found.first if found.size < 2

      %("#{word}" is a value of #{NLtoYAML.listing(found.map { _1.first.label }, "and")}: say which)
    end

    def add_value(s, word, value)
      key = NLtoYAML.normalize(word)
      return "empty value" if key.empty?
      return %("#{word}" already means #{s.values[key]}) if s.values.key?(key) && s.values[key] != value

      s.values[key] = value
      nil
    end

    # The items of a list that "(by default)" follows.
    def marked(text) = text.scan(/(.*?)#{INLINE_DEFAULT}/).filter_map { |(before)| list(before).last }

    def list(text)
      items = text.gsub(INLINE_DEFAULT, "").scan(/"[^"]*"|“[^”]*”|[^,"“]+/).flat_map do |part|
        part.match?(/\A["“]/) ? [part[1..-2]] : part.split(/\s+(?:and|or)\s+|\A\s*(?:and|or)\s+/i)
      end
      items.map { _1.strip.sub(/\A(?:the|an?|either|one\s+of)\s+/i, "") }.reject(&:empty?)
    end

    def bare(text) = NLtoYAML.normalize(text.to_s.delete("\"“”").sub(/\A\s*(?:the|an?)\s+/i, ""))

    def mentions?(text, name) = text.match?(/#{NLtoYAML.whole(NLtoYAML.alternatives([name]))}/i)
  end
end
