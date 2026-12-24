module NLtoYAML
  # Reads one sentence of a request.
  class Reader
    Pick = Struct.new(:value, :phrase, :qualified, :quote)
    # A question left without an answer. Its choices are the possible answers, or nil when any
    # text will do. On the terminal and in an answers file, an answer is one of the choices, or
    # the number or letter shown before it.
    Question = Struct.new(:prompt, :choices) do
      # @return [String] the prompt
      def to_s = prompt
    end
    # What one sentence set, and the questions it left without an answer (problems, a list of {Question}).
    Result = Struct.new(:sentence, :settings, :notes, :problems, :ignored, :skipped, :overrides, :kept,
                        :removed, keyword_init: true) do
      def ok? = problems.empty?
    end

    private_constant :Pick

    # @param schema [Schema]
    # @param asker [NoAsker] answers the questions an unclear sentence raises
    def initialize(schema, asker = NoAsker.new)
      @schema = schema
      @asker = asker
    end

    # @param sentence [String]
    # @param context [Hash{String => Object}] values set by earlier sentences, by key: a setting that
    #   fits them is preferred when a word could be for two settings
    # @return [Result]
    def read(sentence, context = {})
      @sentence = Sentence.new(@schema, sentence)
      @quotes = @sentence.quotes.dup
      @context = context
      @problems = []
      @ignored = []
      @found = {}
      @excluded = {}
      @texts = []
      take_unquoted_texts if @quotes.empty?
      take_values
      take_quoted_values
      give_quotes
      settle_conflicts
      settle_missing
      result
    end

    private

    # In a sentence without quotes, the words after the name of a text setting are its text, and
    # are asked about first: in "The title is Green Days.", green isn't a colour. They're read
    # like any other words when the answer is to leave the text out.
    def take_unquoted_texts
      while (s = @sentence.named.find { unquoted?(_1) })
        @texts << s
        guess = @sentence.words_after(s)
        @sentence.blank(guess, s) unless ask_text(s) == :skip
      end
    end

    # A text setting with words after its name, when no other setting shares that name.
    def unquoted?(s)
      s.quoted? && !@texts.include?(s) && @sentence.words_after(s) && @sentence.said.any? { _1.settings == [s] }
    end

    # In the order of the sentence, which is the order of a list's values and of the questions.
    def take_values = @sentence.hits.group_by { |_, hit| hit.at }.sort.each { |_, group| take_group(group) }

    def take_group(group)
      hit = group.first[1]
      return group.each { |s, h| exclude(s, h.value) } if @sentence.turned_down?(hit, group.map(&:first))

      owners(group.map(&:first), hit.at...hit.stop, %("#{hit.phrase}")).each do |s|
        add_hit(s, group.find { _1.first == s }[1])
      end
    end

    def take_quoted_values
      missing = @sentence.named.reject { _1.quoted? || @found.key?(_1) }
      @quotes.dup.each do |q|
        pool = missing.select { _1.whole?(q.text) }
        next if pool.empty?

        take_quoted(q, pool)
        @quotes.delete(q)
      end
    end

    def take_quoted(q, pool)
      return pool.each { |s| s.find(q.text).each { exclude(s, _1.value) } } if @sentence.negated?(q.at)

      owners(pool, q.at...q.stop, %("#{q.text}")).each { |s| s.find(q.text).each { add_hit(s, _1) } }
    end

    def give_quotes
      negated, quotes = @quotes.partition { @sentence.negated?(_1.at) }
      negated.each do |q|
        @schema.settings.select { _1.whole?(q.text) }.each { |s| s.find(q.text).each { exclude(s, _1.value) } }
      end
      return if quotes.empty?

      named = text_settings_named
      if quotes.size > named.size
        @sentence.name_partly(@schema.quoted - named - @found.keys)
        named = text_settings_named
      end
      share(quotes, named)
    end

    # In the order they're named, like the quotes. A quote left over may be for one that's named
    # by a word of its name only.
    def text_settings_named = @sentence.said.flat_map { _1.settings.select(&:quoted?) }.uniq

    def share(quotes, named)
      if named.empty? then quotes.each { place(_1) }
      elsif named.size == 1 then quotes.each { add_quote(named.first, _1) }
      elsif quotes.size == named.size then quotes.each_with_index { |q, i| pair(q, named[i], named) }
      elsif quotes.size < named.size then quotes.each { ask_owner(_1, named) }
      else quotes.each { |q| (near = @sentence.nearest(named, q.at...q.stop)) ? add_quote(near, q) : place(q, named) }
      end
    end

    def ask_owner(q, named)
      options = named.map { [_1.label, [_1]] } + all_of(named)
      Array(ask(%("#{q.text}" is for which setting?), options)).each { add_quote(_1, q) }
    end

    def pair(q, guess, named)
      near = @sentence.nearest(named, q.at...q.stop)
      return add_quote(guess, q) if near.nil? || near == guess

      options = [[guess.label, [guess]], [near.label, [near]]]
      Array(ask(%("#{q.text}" is for which setting?), options)).each { add_quote(_1, q) }
    end

    def place(q, preferred = [])
      options = place_options(q, preferred)
      return @ignored << q.text if options.empty?

      answer = ask(%(What is "#{q.text}"?), options + [["ignore it", [nil, nil]]])
      return unless answer

      s, h = answer
      return @ignored << q.text unless s

      h ? add_hit(s, h) : add_quote(s, q)
    end

    def place_options(q, preferred)
      matches = @schema.settings.select { _1.whole?(q.text) }.flat_map do |s|
        s.find(q.text).map { |h| ["#{s.label}: #{h.value}", [s, h]] }
      end
      others = @schema.quoted.reject { @found.key?(_1) || preferred.include?(_1) }
      preferred.map { [_1.label, [_1, nil]] } + matches + others.map { [_1.label, [_1, nil]] }
    end

    def settle_conflicts
      @found.to_a.each do |s, picks|
        values = picks.map(&:value).uniq
        next if values.size < 2 || s.many?

        keep = ask("Which #{s.label} did you mean?", values.map { [s.quoted? ? %("#{_1}") : _1, _1] })
        next unless keep

        @found[s] = picks.select { _1.value == keep }
        picks.reject { _1.value == keep }.filter_map(&:quote).uniq.each { place(_1) } if s.quoted?
      end
    end

    def settle_missing
      missing = (@sentence.named + @excluded.keys).uniq - @found.keys - @texts - shadowed
      missing.reject { _1.many? && @excluded.key?(_1) }.each { _1.quoted? ? ask_text(_1) : ask_choice(_1) }
    end

    # Settings named only by words that also name another setting, which got a value or fits
    # better: in "a zebra with a long tongue", the dragon's tongue isn't missing a value.
    def shadowed
      @sentence.named.select do |s|
        @sentence.said.select { _1.settings.include?(s) }.all? do |m|
          others = m.settings - [s]
          others.any? && (others.any? { @found.key?(_1) } || !fitting(m.settings).include?(s))
        end
      end
    end

    def ask_choice(s)
      excluded = @excluded.fetch(s, []).uniq
      left = s.choices - excluded
      return if left.empty?
      return add(s, left.first) if excluded.any? && left.size == 1

      word = @sentence.unknown_word(s)
      close = word ? left.select { similar?(word, _1) } : []
      answer = pick_value(s, choice_prompt(s, excluded, word), left, close)
      add(s, answer) if answer.is_a?(String)
    end

    def choice_prompt(s, excluded, word)
      if excluded.any? then "You said not #{excluded.join(" or ")}. Which #{s.label} then?"
      elsif word then %(I don't know "#{word}". Which #{s.label} did you mean?)
      else "Which #{s.label} did you mean?"
      end
    end

    def pick_value(s, prompt, left, close)
      skip = ["leave it out", :skip]
      return ask(prompt, left.map { [_1, _1] } + [skip]) unless close.any? && close.size < left.size

      answer = ask(prompt, close.map { [_1, _1] } + [["#{s.plural? ? "other" : "another"} #{s.label}", :more], skip])
      answer == :more ? ask("Which #{s.label} then?", (left - close).map { [_1, _1] } + [skip]) : answer
    end

    def similar?(word, value)
      word = NLtoYAML.normalize(word)
      value = NLtoYAML.normalize(value)
      (word.size >= 3 && value.start_with?(word)) || NLtoYAML.distance(word, value) <= [1, value.size / 3].max
    end

    def ask_text(s)
      guess = @sentence.words_after(s)
      options = guess ? [[%("#{guess}"), guess]] : []
      prompt = "What should the #{s.label} be?"
      prompt = %(The #{s.label} #{s.plural? ? "have" : "has"} no quotes. Did you mean "#{guess}"?) if guess
      answer = ask(prompt, options + [[TYPE_IT, :type], ["leave it out", :skip]])
      if answer == :type
        prompt = "Type the #{s.label}:"
        answer = @asker.text(@sentence.text, prompt)&.strip
        @problems << Question.new(prompt, nil) if answer.nil?
      end
      add(s, answer) if answer.is_a?(String) && !answer.empty?
      answer
    end

    def owners(candidates, range, label)
      return candidates if candidates.size < 2

      candidates = fitting(candidates)
      return candidates if candidates.size < 2

      pool = candidates & @sentence.named
      pool = candidates if pool.empty?
      return pool if pool.size == 1

      near = @sentence.nearest(pool, range)
      return [near] if near

      ask("#{label} is for which setting?", pool.map { [_1.label, [_1]] } + all_of(pool)) || []
    end

    # Of settings that belong to choices, the ones whose choice is made ("a zebra with a long
    # tongue" is a zebra's tongue), else the ones whose choice is still open.
    def fitting(candidates)
      made = candidates.select { _1.only.nil? || chosen(_1).include?(_1.owner.last) }
      return made if made.any?(&:only)

      open = candidates.reject { _1.only && chosen(_1).any? && !@schema[_1.owner.first].many? }
      open.any? ? open : candidates
    end

    # The values chosen so far for the setting that s belongs to, in this sentence or earlier ones.
    def chosen(s)
      picks = @found.find { |o, _| o.key == s.owner.first }&.last
      picks ? picks.map(&:value) : Array(@context[s.owner.first])
    end

    def all_of(pool)
      label = { 2 => "both", 3 => "all three" }[pool.size]
      label ? [[label, pool]] : []
    end

    def ask(prompt, options)
      choices = options.map(&:first)
      index = @asker.choose(@sentence.text, prompt, choices)
      return options[index][1] if index

      @problems << Question.new(prompt, choices)
      nil
    end

    def add(setting, value, phrase = value, qualified: false, quote: nil)
      (@found[setting] ||= []) << Pick.new(value, phrase, qualified, quote)
    end

    def add_quote(setting, q) = add(setting, q.text, quote: q)

    def add_hit(setting, hit) = add(setting, hit.value, hit.phrase, qualified: hit.qualified)

    def exclude(setting, value) = (@excluded[setting] ||= []) << value

    # All the values found for a list, the first one otherwise.
    def value_of(s) = s.many? ? @found[s].map(&:value).uniq : @found[s].first.value

    def result
      found = @schema.settings.select { @found.key?(_1) }
      values = found.to_h { [_1.key, value_of(_1)] }
      notes = found.filter_map { |s| (shade = @found[s].find(&:qualified)) && [s.key, shade.phrase] }.to_h
      removed = @excluded.select { |s, _| s.many? }.to_h { |s, gone| [s.key, gone.uniq] }
      skipped = values.empty? && [@problems, @ignored, @sentence.named, @excluded].all?(&:empty?)
      Result.new(sentence: @sentence.text, settings: values, notes:, problems: @problems, ignored: @ignored, skipped:,
                 overrides: [], kept: {}, removed:)
    end
  end
end
