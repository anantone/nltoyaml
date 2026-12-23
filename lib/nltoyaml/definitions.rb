module NLtoYAML
  # The sentence patterns definitions are read with, and what a sentence that fits one says.
  module DefinitionForms
    CALLED = /\A(?:the\s+)?(?<subject>.+?)\s+(?:is|are|can|may)\s+also\s+(?:be\s+)?(?:called|known\s+as|named)\s+
              (?<names>.+)\z/ix
    # Words that say a setting takes several values.
    MANY = /several|some|many|one\s+or\s+(?:more|several)/i
    # The same with "of", and those that only say so with it: "any text" and "more than one year"
    # are something else.
    MANY_OF = /(?:#{MANY}|(?:more\s+than|at\s+least)\s+one|any(?:\s+(?:number|combination))?)\s+of\b/i
    # Those that say so before a colon, with or without a name: "multiple powers: fire or air".
    MANY_NAMED = /(?:(?:more\s+than|at\s+least)\s+one|multiple)(?=[^:"“,()]*:\s)/i
    # After "is" or "are", the values follow "one of", "either" or words for several that end with "of".
    CHOICE = /\A(?:the\s+)?(?<subject>.+?)\s+
              (?:(?:can|could|may|must|should|will)\s+(?<also>also\s+)?(?:be|(?<has>have))
                |(?:is|are)(?<also2>\s+also)?(?:\s+(?:one\s+of|either)|(?=\s+#{MANY_OF})))
              \s*:?\s+(?<values>.+)\z/ix
    MEANS = /\A(.+?)\s+(?:also\s+)?(?:means?|stands?\s+for)\s+(.+)\z/i
    NEVER = /\A(?<subject>.+?)\s+(?:(?:does|do|can|may|must|should|will)\s*(?:not|n['’]t)|cannot|never)\s+
             (?:have|has|get)\s+(?:an?\s+|any\s+)?(?<what>.+)\z/ix
    HAS_NO = /\A(?<subject>.+?)\s+(?:has|have)\s+no\s+(?<what>.+)\z/i
    INLINE_DEFAULT = /\s*\((?:by\s+default|the\s+default|default)\)/i
    DEFAULT_FIRST = /\Aby\s+default,?\s+(?<subject>.+?)\s+(?:is|are|will\s+be)\s+(?<value>.+)\z/i
    DEFAULT_LAST = /\A(?<subject>.+?)\s+(?:is|are|will\s+be)\s+(?<value>.+?),?\s+by\s+default\z/i
    # The owner keeps the s that only an apostrophe follows: "the glasses' colour", "the boss' office".
    POSSESSIVE = /\A(?:the\s+|an?\s+)?(?<owner>.+?)(?:['’]s|(?<=s)['’])\s+(?<name>.+)\z/i
    # The same words at the start of the values, unless they're a value themselves ("many or few").
    SEVERAL = /\A(?:#{MANY_OF}|#{MANY}|#{MANY_NAMED})\s*:?\s+(?!(?:and|or)\s)/i
    # A name before the values, as in "several powers: fire or air". The colon of a value like
    # 16:9 has no space after it.
    NAMED_LIST = /\A(?<name>[^:"“,()]+?)\s*:\s+(?<items>.+)\z/
    # Words before a colon that name nothing: "several of these: …", "several possible values: …".
    THOSE = /\A(?:the\s+)?(?:these|those|them|following)\b
             |\b(?:values?|options?|choices?|possibilit(?:y|ies)|alternatives?|variants?|kinds?|types?|ones?)\z/ix
    # A value that tries to say it's the default, in a way that isn't read.
    ODD_DEFAULT = /\bby\s+default\b|\bdefault\s*:|\(.*\bdefault\b|\bdefault\b.*\)/i
    PRONOUN = /\A(?:it|they|this|that)\z/i
    SHADES = /\b(?:shades?|tints?)\b/i
    FREE_TEXT = /\bquot(?:es?|ed)\b|\Aany(?:thing|\s+text)\b/i
    # The words that come before the values of a list, and before a value, without being part
    # of them: "either a small or a large".
    EITHER = /(?:either|one\s+of)/i
    ARTICLE = /(?:the|an?)/i
    private_constant :MANY, :MANY_OF, :MANY_NAMED, :CALLED, :CHOICE, :MEANS, :NEVER, :HAS_NO, :INLINE_DEFAULT,
                     :DEFAULT_FIRST, :DEFAULT_LAST, :POSSESSIVE, :SEVERAL, :NAMED_LIST, :THOSE, :ODD_DEFAULT, :PRONOUN,
                     :SHADES, :FREE_TEXT, :EITHER, :ARTICLE
    # The kinds of sentences, in the order they're tried.
    FORMS = [[:called, [CALLED]], [:default, [DEFAULT_FIRST, DEFAULT_LAST]], [:never, [NEVER, HAS_NO]],
             [:choice, [CHOICE]], [:means, [MEANS]]].freeze
    private_constant :FORMS

    private

    # The values part of a choice, whether it's a list, and the name given before a colon.
    def value_text(m)
      text = m[:values]
      many = text.match?(SEVERAL)
      text = text.sub(SEVERAL, "")
      named = text.match(NAMED_LIST)
      named ? [named[:items], many, named[:name]] : [text, many, nil]
    end

    # The owner and the name of its part, when a sentence is about something's part: "An animal's
    # state …", or "A pizza can have several toppings: …", which says the same as "A pizza's
    # toppings can be any of …".
    def part(m)
      _, many, name = value_text(m)
      if (poss = m[:subject].strip.match(POSSESSIVE)) then [poss[:owner], bare(poss[:name])]
      elsif m[:has] && many && name && !name.match?(THOSE) then [m[:subject], bare(name)]
      end
    end

    # The word all the values end with, if there is one, and the values without it: "crust", then
    # thin and thick. Not for values in quotes, nor when a name comes before a colon.
    def shared_noun(m)
      text, _, name = value_text(m)
      head_noun(list(text), nil) if m[:has] && !name && !text.match?(/["“]/)
    end

    # "a forked tongue or a normal tongue" are values of a tongue: forked or normal.
    def head_noun(items, phrase)
      words = items.map(&:split)
      return [phrase, items] unless words.any? && words.all? { _1.size > 1 }

      heads = words.map { NLtoYAML.singular(_1.last.downcase) }.uniq
      return [phrase, items] unless heads.size == 1 && (phrase.nil? || NLtoYAML.singular(phrase) == heads.first)

      [phrase || NLtoYAML.normalize(words.first.last), words.map { _1[0..-2].join(" ") }]
    end

    # The values of a list. One in quotes is kept as it's written, and the article before it
    # isn't a value: a "big one" or "The Works".
    def list(text)
      parts = text.gsub(INLINE_DEFAULT, "").scan(/"[^"]*"|“[^”]*”|[^,"“]+/)
      items = parts.each_with_index.flat_map do |part, i|
        next [part[1..-2]] if part.match?(/\A["“]/)

        words = part.split(/\s+(?:and|or)\s+|\A\s*(?:and|or)\s+/i, -1)
        words.pop if words.last.match?(/\A\s*(?:#{EITHER}\s+)?#{ARTICLE}?\s*\z/) && parts[i + 1]&.match?(/\A["“]/)
        words.map { _1.strip.sub(/\A#{EITHER}\s+/, "").sub(/\A#{ARTICLE}\s+/, "") }
      end
      items.map(&:strip).reject(&:empty?)
    end

    def bare(text) = NLtoYAML.normalize(text.to_s.delete("\"“”").sub(/\A\s*(?:the|an?)\s+/i, ""))

    def single(text) = NLtoYAML.singular(bare(text))
  end
  private_constant :DefinitionForms

  # What the choice sentences are about, worked out before any of them is read.
  class DefinitionOutline
    include DefinitionForms

    Words = Struct.new(:about, :names, :given)
    private_constant :Words

    # @return [Array<Integer>] the sentences to read in the second round, in the order to read
    #   them: those about a value of another setting ("A dragon can have …"), about something's
    #   part ("An animal's state …") or about what a thing has ("A pizza can have a thin crust or
    #   a thick crust.")
    attr_reader :later

    # @param typed [Array<Array>] the sentences, each with its kind and what its pattern found
    def initialize(typed)
      @typed = typed
      choices = typed.each_index.select { typed[_1][1] == :choice }.to_h { [_1, typed[_1][2]] }
      @listed = choices.transform_values { |m| list(value_text(m).first).map { single(_1) } }
      @claims = claims(choices)
      @shared = shared
      count_leftovers
      values = @listed.values.flatten
      @later = owners_first(choices.select { |i, m| dependent?(i, m, values) }.keys)
    end

    # @param index [Integer] a sentence
    # @return [Boolean] whether it says what a thing has with a word all its values end with,
    #   as "A pizza can have a thin crust or a thick crust." does
    def shared?(index) = @shared.include?(index)

    private

    def dependent?(index, m, values) = part(m) || shared?(index) || values.include?(single(m[:subject]))

    # The sentences in the order they're written, except that one about something comes after
    # those that name that thing or give it as a value: "The crust's edge …" after "A pizza's
    # crust …", wherever that one is.
    def owners_first(later)
      before = read_before(later)
      later.each_with_object([]) do |index, order|
        waiting = order.include?(index) ? [] : [index]
        until waiting.empty?
          needed = before[waiting.last].find { !order.include?(_1) && !waiting.include?(_1) }
          needed ? waiting.push(needed) : order.push(waiting.pop)
        end
      end
    end

    # For each sentence, the ones to read before it: those that name what it's about, and those
    # that give it as a value.
    def read_before(later)
      words = later.to_h { [_1, words(_1)] }
      named = pairs(later) { |a, b| @claims[a].first && words[a].names.intersect?(words[b].about) }
      given = pairs(later) { |a, b| words[a].given.intersect?(words[b].about) }
      without_circles(named.to_h { |i, first| [i, first | given[i]] })
    end

    # What a sentence is about and the part it names, in the singular and the plural, and the
    # values it gives.
    def words(index)
      owner, name = @claims[index]
      Words.new(numbers(owner || name), numbers(name), @listed[index])
    end

    # Two sentences about a part that each wait for the other are read in the order they're
    # written: in "A tree's leaves …" and "The leaves' shape can be a tree or a heart.", the first
    # one says what the settings are about. A plain sentence still comes after the one that gives
    # its subject as a value, since it's about that value wherever it is.
    def without_circles(before)
      after = Hash.new { |found, i| found[i] = reached(before, i) }
      before.to_h { |i, first| [i, @claims[i].first ? first.reject { after[_1].include?(i) } : first] }
    end

    # For each sentence, the ones the block picks.
    def pairs(later) = later.to_h { |second| [second, later.select { |first| yield(first, second) }] }

    def numbers(word) = [word, NLtoYAML.singular(word), NLtoYAML.plural(word)]

    # The sentences to read before one, and before those, and so on.
    def reached(before, index)
      found = [index]
      found.each { |i| before[i].each { found << _1 unless found.include?(_1) } }
      found
    end

    # The values of a sentence read by the word they all end with are the words before it: thin
    # and thick. That goes for what a thing has, and for what a value of another setting has.
    def count_leftovers
      counted = []
      loop do
        values = @listed.values.flatten
        more = @claims.select { |i, (owner, _, rest)| rest && (shared?(i) || values.include?(owner)) }.keys - counted
        break if more.empty?

        more.each { @listed[_1] += @claims[_1].last }
        counted += more
      end
    end

    # The sentences that say what a thing has with a word all their values end with: "A pizza can
    # have a thin crust or a thick crust." They're read that way only when nothing else in the
    # definitions goes against it: neither the pizza nor the crust is a value, another word for
    # one, or what another sentence is about, and no sentence counts on the values as written.
    def shared
      words = values_given + said
      settings, values = named
      @claims.filter_map do |i, (owner, name, rest)|
        next unless rest && !words.intersect?([owner, name])
        next if settings.include?(owner) || @listed[i].intersect?(values)

        written = @listed[i] + (rest & values_given(except: i))
        i if @claims.except(i).each_value.none? { named_elsewhere?(_1, owner, name) || about?(_1, written, rest) }
      end
    end

    # The values the sentences give, as written and without the word they all end with.
    def values_given(except: nil)
      (@listed.except(except).values + @claims.except(except).values.map { _1.last.to_a }).flatten
    end

    # Whether another sentence is about the thing as a setting, about a part of the same name
    # that isn't this thing's, or about what that part has.
    def named_elsewhere?((owner, name, rest), thing, part)
      name == thing || (name == part && owner != thing) || (rest && owner == part)
    end

    # Whether another sentence is about one of the values as it's written ("A thick crust can
    # have …"), or without its last word if another setting has that value too, or is a setting
    # called like one without its last word ("The thin can be …").
    def about?((owner, name, _), written, rest)
      written.include?(owner || name) || (owner.nil? && rest.include?(name))
    end

    # What each choice sentence is about. One value alone doesn't say what a thing has, unless
    # another sentence is about the same part of it: "A pizza can have a stuffed crust." is about
    # the pizza. Nor do values that end with the thing's own name: "a front page or a back page".
    def claims(choices)
      found = choices.transform_values { claim(_1) }
      values = @listed.values.flatten
      found.to_h do |i, (owner, name, rest)|
        alone = rest&.one? && !values.include?(owner)
        alone &&= found.except(i).each_value.none? { _1.first(2) == [owner, name] }
        [i, alone || (rest && owner == name) ? [nil, owner, nil] : [owner, name, rest]]
      end
    end

    # Whose part a choice sentence is about, what it names, and its values without the word they
    # all end with, if there is one: pizza, crust, then thin and thick, for "A pizza can have a
    # thin crust or a thick crust."
    def claim(m)
      owner, phrase = part(m)
      noun, rest = shared_noun(m) unless owner
      if owner then [single(owner), single(phrase), nil]
      elsif noun then [single(m[:subject]), single(noun), rest.map { single(_1) }]
      else [nil, single(m[:subject]), nil]
      end
    end

    # What the sentences of a kind found.
    def found(type) = @typed.select { _1[1] == type }.map(&:last)

    # The words given as another name or as another word for a value: "… is also called the
    # base", "Base means …".
    def said
      (found(:called).flat_map { list(_1[:names]) } + found(:means).flat_map { list(_1[1]) }).map { single(_1) }
    end

    # What the other kinds of sentences take for a setting, then what they take for a value: "The
    # pizza is also called …", "… has no pizza", "By default, the pizza is thin crust.", "Deep pan
    # means thick crust."
    def named
      meant = found(:means).map { _1[2] }
      settings = (found(:called) + found(:default)).map { _1[:subject] } + found(:never).map { _1[:what] }
      values = found(:default).flat_map { list(_1[:value]) }
      [settings + meant, values + meant].map { |words| words.map { single(_1) } }
    end
  end
  private_constant :DefinitionOutline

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
      @outline = DefinitionOutline.new(typed)
      later = @outline.later
      messages = {}
      passes = [[:choice, false], [:choice, true], [:called], [:means], [:shades], [:default], [:never]]
      passes.each do |pass, second|
        add_head_nouns if pass == :called
        indices = second ? later : typed.each_index.select { typed[_1][1] == pass && !later.include?(_1) }
        indices.each do |i|
          sentence, type, m = typed[i]
          @index = i
          messages[i] = send(type, m, sentence)
        end
      end
      messages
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

    def choice(m, _sentence)
      text, many, name = value_text(m)
      target = target(m, name, text)
      return target if target.is_a?(String)

      phrase, only, items = target
      s = @settings[key_for(phrase, only)] || find(phrase) { _1.only == only } || create(phrase, only)
      @touched[@index] = s
      written = list(text)
      defaults = marked(text).filter_map { |item| (at = written.index(item)) && items[at] }
      fill(s, text, items, many, m[:also] || m[:also2]) || mark_default(s, defaults & s.choices)
    end

    # What a choice sentence is about: [phrase, only, items], or a message saying what's wrong.
    def target(m, name, text)
      items = list(text)
      owner, phrase = part(m)
      return under(owner, phrase, items, text) if owner

      subject = m[:subject]
      if (s = resolve(subject)) then return [s.phrase, s.only, items]
      elsif !value_of(subject) then return had_by_thing(m) || [bare(subject), nil, items]
      end

      under(subject, name && bare(name), items, text)
    end

    # "A pizza can have a thin crust or a thick crust." says the same as "A pizza's crust can be
    # thin or thick."
    def had_by_thing(m) = (about_thing(m[:subject], *shared_noun(m)) if @outline.shared?(@index))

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

      own = "For a setting of its own, give it a name that isn't a value."
      %("#{value}" is a value of #{setting.label}: say what these are, like "A #{value}'s … can be …". #{own})
    end

    # "A tree's leaves", when a tree is neither a setting nor a value: the settings are about a
    # tree, and leaves is one of them. Only one such thing is allowed, so a typo doesn't go unseen.
    def about_thing(owner, phrase, items)
      name = single(owner)
      return %(don't know what "#{bare(owner)}" is) unless phrase

      @thing ||= name
      return %(don't know what "#{bare(owner)}" is: the settings are about a #{@thing}) unless @thing == name

      [phrase, nil, items]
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
      return NLtoYAML.keyword(phrase) unless only

      owner_key, value = only.first
      (@settings[owner_key].path[0..-2] + [value, phrase].map { NLtoYAML.keyword(_1) }).join(".")
    end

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

    # A setting is also named by the last word of its name, unless another setting has that word
    # in its name or as a value: with a mode that can be light, "light" isn't the background light.
    def add_head_nouns
      @settings.each_value do |s|
        head = s.phrase.split.last
        taken = @settings.each_value.any? { |o| !o.equal?(s) && (mentions?(o.phrase, head) || o.values.key?(head)) }
        s.names |= [head] unless taken
      end
    end

    def unknown(subject)
      name = single(subject)
      same = @settings.values.select { NLtoYAML.singular(_1.phrase) == name && _1.only }
      return %(don't know which setting "#{bare(subject)}" is) if same.size < 2

      %(#{NLtoYAML.listing(same.map(&:label), "and")} are both called "#{bare(subject)}": ) +
        %(say which, like "The #{same.first.label} …")
    end

    # The setting a text names: "the theme colour", "zebras", "a dragon's tongue".
    def resolve(text)
      text = text.to_s.strip
      if (poss = text.match(POSSESSIVE))
        whole = find(poss[:owner]) || single(poss[:owner]) == @thing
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

    def mentions?(text, name) = text.match?(/#{NLtoYAML.whole(NLtoYAML.alternatives([name]))}/i)
  end
end
