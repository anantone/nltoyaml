module NLtoYAML
  class Reader
    Quote = Struct.new(:text, :at, :stop)
    Pick = Struct.new(:value, :phrase, :qualified, :quote)
    Result = Struct.new(:sentence, :settings, :notes, :problems, :ignored, :skipped, :overrides, :kept) do
      def ok? = problems.empty?
    end

    COPULA = /\A\s*(?:[:=]|(?:is|are|was|were|be|will|would|should|must|shall|can|could|to|set|called|named
                              |reads?|says?)\b)\s*/ix
    CLAUSE_END = /[,;:]|\bbut\b|\b(?:and|or|so|then)\s+(?=(?:i|we|you|it|they|use|make|set|want|like|prefer
                                                          |choose|pick|go|keep|change|switch|try|need|please)\b)/ix

    def initialize(schema, asker = NoAsker.new)
      @schema = schema
      @asker = asker
    end

    def read(sentence)
      @sentence = sentence
      @problems = []
      @ignored = []
      @found = {}
      @excluded = {}
      read_quotes
      @said = @schema.mentions(@plain)
      @named = @said.flat_map(&:settings).uniq
      @negated = negations
      take_values
      take_quoted_values
      give_quotes
      settle_conflicts
      settle_missing
      result
    end

    private

    def read_quotes
      @quotes = []
      @plain = @sentence.gsub(QUOTED) do
        m = Regexp.last_match
        text = (m[1] || m[2]).strip
        @quotes << Quote.new(text, m.begin(0), m.end(0)) unless text.empty? || @quotes.any? { _1.text == text }
        " " * m[0].length
      end
    end

    def negations
      @plain.to_enum(:scan, NEGATION).map do
        m = Regexp.last_match
        m.begin(0)...(@plain.index(CLAUSE_END, m.end(0)) || @plain.size)
      end
    end

    def negated?(at) = @negated.any? { _1.cover?(at) }

    def take_values
      hits = @schema.settings.reject(&:quoted?).flat_map { |s| s.find(@plain).map { [s, _1] } }
      hits.group_by { |_, hit| hit.at }.each_value { take_group(_1) }
    end

    def take_group(group)
      hit = group.first[1]
      return group.each { |s, h| exclude(s, h.value) } if negated?(hit.at)

      owners(group.map(&:first), hit.at...hit.stop, %("#{hit.phrase}")).each do |s|
        add_hit(s, group.find { _1.first == s }[1])
      end
    end

    def take_quoted_values
      missing = @named.reject { _1.quoted? || @found.key?(_1) }
      @quotes.dup.each do |q|
        pool = missing.select { _1.whole?(q.text) }
        next if pool.empty?

        take_quoted(q, pool)
        @quotes.delete(q)
      end
    end

    def take_quoted(q, pool)
      return pool.each { |s| s.find(q.text).each { exclude(s, _1.value) } } if negated?(q.at)

      owners(pool, q.at...q.stop, %("#{q.text}")).each { |s| s.find(q.text).each { add_hit(s, _1) } }
    end

    def give_quotes
      negated, quotes = @quotes.partition { negated?(_1.at) }
      negated.each do |q|
        @schema.settings.select { _1.whole?(q.text) }.each { |s| s.find(q.text).each { exclude(s, _1.value) } }
      end
      share(quotes, @said.flat_map { _1.settings.select(&:quoted?) }.uniq) if quotes.any?
    end

    def share(quotes, named)
      if named.empty? then quotes.each { place(_1) }
      elsif named.size == 1 then quotes.each { add_quote(named.first, _1) }
      elsif quotes.size == named.size then quotes.each_with_index { |q, i| pair(q, named[i], named) }
      elsif quotes.size < named.size then quotes.each { ask_owner(_1, named) }
      else quotes.each { |q| (near = nearest(named, q.at...q.stop)) ? add_quote(near, q) : place(q, named) }
      end
    end

    def ask_owner(q, named)
      options = named.map { [_1.phrase, [_1]] } + all_of(named)
      Array(ask(%("#{q.text}" is for which setting?), options)).each { add_quote(_1, q) }
    end

    def pair(q, guess, named)
      near = nearest(named, q.at...q.stop)
      return add_quote(guess, q) if near.nil? || near == guess

      options = [[guess.phrase, [guess]], [near.phrase, [near]]]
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
        s.find(q.text).map { |h| ["#{s.phrase}: #{h.value}", [s, h]] }
      end
      others = @schema.quoted.reject { @found.key?(_1) || preferred.include?(_1) }
      preferred.map { [_1.phrase, [_1, nil]] } + matches + others.map { [_1.phrase, [_1, nil]] }
    end

    def settle_conflicts
      @found.to_a.each do |s, picks|
        values = picks.map(&:value).uniq
        next if values.size < 2

        keep = ask("Which #{s.phrase} did you mean?", values.map { [s.quoted? ? %("#{_1}") : _1, _1] })
        next unless keep

        @found[s] = picks.select { _1.value == keep }
        picks.reject { _1.value == keep }.filter_map(&:quote).uniq.each { place(_1) } if s.quoted?
      end
    end

    def settle_missing
      (@named + @excluded.keys).uniq.reject { @found.key?(_1) }.each { _1.quoted? ? ask_text(_1) : ask_choice(_1) }
    end

    def ask_choice(s)
      excluded = @excluded.fetch(s, []).uniq
      left = s.choices - excluded
      return if left.empty?

      word = unknown_word(s)
      close = word ? left.select { similar?(word, _1) } : []
      answer = pick_value(s, choice_prompt(s, excluded, word), left, close)
      add(s, answer) if answer.is_a?(String)
    end

    def choice_prompt(s, excluded, word)
      if excluded.any? then "You said not #{excluded.join(" or ")}. Which #{s.phrase} then?"
      elsif word then %(I don't know "#{word}" as a #{s.phrase}. Which one did you mean?)
      else "Which #{s.phrase} did you mean?"
      end
    end

    def pick_value(s, prompt, left, close)
      skip = ["leave it out", :skip]
      return ask(prompt, left.map { [_1, _1] } + [skip]) unless close.any? && close.size < left.size

      answer = ask(prompt, close.map { [_1, _1] } + [["another #{s.phrase}", :more], skip])
      answer == :more ? ask("Which #{s.phrase} then?", (left - close).map { [_1, _1] } + [skip]) : answer
    end

    def similar?(word, value)
      word = NLtoYAML.normalize(word)
      value = NLtoYAML.normalize(value)
      (word.size >= 3 && value.start_with?(word)) || distance(word, value) <= [1, value.size / 3].max
    end

    def distance(a, b)
      row = (0..b.size).to_a
      a.each_char.with_index(1) do |ca, i|
        prev = row[0]
        row[0] = i
        b.each_char.with_index(1) do |cb, j|
          prev, row[j] = row[j], [row[j] + 1, row[j - 1] + 1, prev + (ca == cb ? 0 : 1)].min
        end
      end
      row[b.size]
    end

    def ask_text(s)
      guess = words_after(s)
      options = guess ? [[%("#{guess}"), guess]] : []
      prompt = guess ? %(The #{s.phrase} has no quotes. Did you mean "#{guess}"?) : "What should the #{s.phrase} be?"
      answer = ask(prompt, options + [["type it", :type], ["leave it out", :skip]])
      if answer == :type
        answer = @asker.text(@sentence, "Type the #{s.phrase}:")&.strip
        @problems << "What should the #{s.phrase} be?" if answer.nil?
      end
      add(s, answer) if answer.is_a?(String) && !answer.empty?
    end

    def owners(candidates, range, label)
      return candidates if candidates.size < 2

      pool = candidates & @named
      pool = candidates if pool.empty?
      return pool if pool.size == 1

      near = nearest(pool, range)
      return [near] if near

      ask("#{label} is for which setting?", pool.map { [_1.phrase, [_1]] } + all_of(pool)) || []
    end

    def nearest(pool, range)
      scored = @said.flat_map do |m|
        (m.settings & pool).map { [gap(m, range), m.at < range.begin ? 0 : 1, _1] }
      end
      return if scored.empty?

      best = scored.map { _1.take(2) }.min
      winners = scored.select { _1.take(2) == best }.map(&:last).uniq
      winners.first if winners.size == 1
    end

    def gap(mention, range)
      between = mention.at < range.begin ? @plain[mention.stop...range.begin] : @plain[range.end...mention.at]
      between.to_s.scan(/[[:alnum:]'’]+/).count { !ARTICLES.include?(_1.downcase) }
    end

    def all_of(pool)
      if pool.size.between?(2, 3)
        [[pool.size == 2 ? "both" : "all three", pool]]
      else
        []
      end
    end

    def words_after(s)
      mention = @said.find { _1.settings.include?(s) } or return
      rest = @plain[mention.stop..]
      rest = rest.sub(COPULA, "") while rest.match?(COPULA)
      guess = rest[/\A[^,;.!?]*/].sub(/\s+(?:and|but|or|with|for)\s.*\z/i, "").strip
      guess unless guess.empty?
    end

    def unknown_word(s)
      mention = @said.find { _1.settings.include?(s) } or return
      before = @plain[0...mention.at].scan(/[[:alnum:]'’-]+/).reverse.find { !ARTICLES.include?(_1.downcase) }
      words = words_after(s).to_s.split
      words << before if before && !FILLER.include?(before.downcase)
      words.find { !FILLER.include?(_1.downcase) && !_1.match?(NEGATION) }
    end

    def ask(prompt, options)
      index = @asker.choose(@sentence, prompt, options.map(&:first))
      return options[index][1] if index

      @problems << prompt
      nil
    end

    def add(setting, value, phrase = value, qualified: false, quote: nil)
      (@found[setting] ||= []) << Pick.new(value, phrase, qualified, quote)
    end

    def add_quote(setting, q) = add(setting, q.text, quote: q)

    def add_hit(setting, hit) = add(setting, hit.value, hit.phrase, qualified: hit.qualified)

    def exclude(setting, value) = (@excluded[setting] ||= []) << value

    def result
      values = {}
      notes = {}
      @schema.settings.each do |s|
        next unless (picks = @found[s])

        values[s.key] = picks.first.value
        shade = picks.find(&:qualified)
        notes[s.key] = shade.phrase if shade
      end
      skipped = values.empty? && @problems.empty? && @ignored.empty? && @named.empty? && @excluded.empty?
      Result.new(@sentence, values, notes, @problems, @ignored, skipped, [], {})
    end
  end
end
