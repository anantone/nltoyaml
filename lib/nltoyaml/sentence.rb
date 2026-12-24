module NLtoYAML
  # One sentence of a request, as it's read: its quoted texts set apart, and where the names of
  # the settings, their values and the negations are.
  class Sentence
    Quote = Struct.new(:text, :at, :stop)

    COPULA = /\A\s*(?:[:=]|(?:is|are|was|were|be|will|would|should|must|shall|can|could|to|set|called|named
                              |reads?|says?)\b)\s*/ix
    CLAUSE_END = /[,;:]|\bbut\b|\b(?:and|or|so|then)\s+(?=(?:i|we|you|it|they|use|make|set|want|like|prefer
                                                          |choose|pick|go|keep|change|switch|try|need|please)\b)/ix
    # Where a value usually sits: after "is", "be" (as in "should be") or a colon, up to the end of
    # the clause. The colon of 9:00 isn't such a place, and the point of 1.5 doesn't end the clause.
    VALUE_SPOT = /(?:\b(?:is|are|be|was|were)\b|:(?!(?<=\d:)\d))\s*((?:[^,;.!?]|(?<=\d)\.(?=\d))*)/i
    # A word, with the apostrophes and hyphens inside it but not the marks around it. A number
    # like 1.5 or 16:9 is one word.
    WORD = /[[:alnum:]]+(?:(?:['’-]|(?<=\d)[.:](?=\d))[[:alnum:]]+)*/
    # Words that link a name and its value, with no distance between them.
    LINKS = (ARTICLES + %w[is are was were be been will would should must shall can could may might to]).freeze
    # What follows a value that's turned down: "Red is not what I want."
    REJECTED = /\A\s+(?:(?:is|are|was|were)\s+(?:not|never|no\s+longer)\b
                       |(?:is|are|was|were|does|do|did|wo|ca)n['’]t\b)/ix
    # The same with the other verbs written in full: "Red does not work.", "Red cannot be used."
    # Not "do not", which gives an order more often than it follows a value: "… do not be late."
    REJECTED_IN_FULL = /\A\s+(?:cannot\b|(?:does|did|will|can)\s+(?:not|never|no\s+longer)\b)/i
    # A word with a capital letter. After a value, it starts a new line of the request.
    NEW_LINE = /\A\s+\p{Lu}\p{Ll}/
    # What joins two values: "red and blue", "the red or the blue".
    LISTED = /\A\s+(?:and|or)\s+(?:(?:the|an?)\s+)?\z/i
    # After a name, the verb of a clause of its own: "… and the border should be thin."
    VERB = /\A\s*(?:[:=]|(?:is|are|was|were|will|won|would|should|must|shall|can|could|may|might|has|have)
                       (?:n['’]t)?\b)/ix
    # Before that name, the word that starts the clause.
    JOINED = /\b(?:and|or|so|then)\s+(?:(?:the|an?|my|our|your|its)\s+)?\z/i
    # Web and email addresses. A value or a name isn't read inside one.
    ADDRESS = %r{(?:[a-z][a-z0-9+.-]*://|\bwww\.)\S+(?<![.,;:!?)\]])|[^\s@]+@[^\s@]+\.[^\s@]*[[:alnum:]]}i
    # The words after a name that may be its text: up to a comma or the end of the sentence,
    # with the periods inside "example.com", "1.2" or "Mr. Fox".
    TEXT = /\A(?:#{ABBREVIATION}|[^,;.!?]|[.!?](?=\S)|(?<=\d),(?=\d))*/
    private_constant :Quote, :COPULA, :CLAUSE_END, :VALUE_SPOT, :WORD, :LINKS, :REJECTED, :REJECTED_IN_FULL,
                     :NEW_LINE, :LISTED, :VERB, :JOINED, :ADDRESS, :TEXT

    # @return [String] the sentence as it's written
    attr_reader :text
    # @return [Array<Quote>] the quoted texts, each one once
    attr_reader :quotes
    # @return [Array<Array(Setting, Setting::Hit)>] the values found outside the quotes
    attr_reader :hits
    # @return [Array<Schema::Mention>] where settings are named, in order
    attr_reader :said
    # @return [Array<Setting>] the settings named, in order
    attr_reader :named

    # @param schema [Schema]
    # @param text [String]
    def initialize(schema, text)
      @schema = schema
      @text = text
      @quotes = []
      plain = text.gsub(QUOTED) do
        m = Regexp.last_match
        quote = (m[1] || m[2]).strip
        @quotes << Quote.new(quote, m.begin(0), m.end(0)) unless quote.empty? || @quotes.any? { _1.text == quote }
        " " * m[0].length
      end
      @plain = plain.gsub(/[[:space:]]/, " ")
      read
    end

    # Takes the words after the name of the setting s out of the sentence: they're its text,
    # written without quotes, and not to be read as anything else.
    def blank(guess, s)
      @plain[@plain.index(guess, mention_of(s).stop), guess.size] = " " * guess.size
      read
    end

    # Names the candidates that have a word of their name in the sentence: in `every subject
    # should start with "[LPJ]"`, "subject" is the subject prefix.
    def name_partly(candidates)
      taken = (@said + @hits.map(&:last)).map { _1.at..._1.stop }
      @said = (@said + @schema.partial_mentions(@plain, candidates, taken)).sort_by(&:at)
    end

    # Whether what's at this place is negated, like the value after "not".
    def negated?(at) = @negated.any? { _1.cover?(at) }

    # Whether a value of these settings is turned down, before or after it: "not red", "Red is not
    # what I want.", "Red does not work."
    def turned_down?(hit, settings)
      negated?(hit.at) || verb_at?(hit.stop, REJECTED) || turned_down_in_full?(hit, settings)
    end

    # The setting of the pool that's named nearest to a value or a quote (the range it takes in
    # the sentence), if there's just one.
    def nearest(pool, range)
      scored = @said.flat_map do |m|
        (m.settings & pool).map { [apart?(m, range) ? 1 : 0, gap(m, range), m.at < range.begin ? 0 : 1, _1] }
      end
      return if scored.empty?

      best = scored.map { _1.take(3) }.min
      winners = scored.select { _1.take(3) == best }.map(&:last).uniq
      winners.first if winners.size == 1
    end

    # The words after the name of a setting, up to the end of the clause: its text, if it's
    # written without quotes.
    def words_after(s, text = @plain)
      mention = mention_of(s) or return
      rest = text[mention.stop..]
      rest = rest.sub(COPULA, "") while rest.match?(COPULA)
      guess = rest[TEXT].sub(/\s+(?:and|but|or|with|for)\s.*\z/i, "")
      guess = guess.gsub(/\A['‘’"“”«»\s]+|['‘’"“”«»\s]+\z/, "")
      guess unless guess.empty?
    end

    # The word meant as a value that isn't one: first where values sit, after a "be" verb or a
    # colon ("The colour of the theme should be teal"), else next to the setting's name. Its own
    # values aren't such words: one is in the sentence when it went to another setting, or when
    # it's part of a longer value, like the white of "white on black" stripes.
    def unknown_word(s)
      mention = mention_of(s) or return
      text = without(s.find(@plain))
      spot = text[mention.stop..][VALUE_SPOT, 1]
      found = spot&.scan(WORD)&.find { value_word?(_1) }
      return found if found

      before = text[0...mention.at].scan(WORD).reverse.find { !ARTICLES.include?(_1.downcase) }
      words = words_after(s, text).to_s.scan(WORD)
      words << before if before && !@schema.filler.include?(before.downcase)
      words.find { value_word?(_1) }
    end

    private

    def read
      @addresses = @plain.to_enum(:scan, ADDRESS).map { Regexp.last_match.begin(0)...Regexp.last_match.end(0) }
      @hits = values_found
      @said = unshadowed(@schema.mentions(@plain)).reject { in_address?(_1.at, _1.stop) }
      @named = @said.flat_map(&:settings).uniq
      @hits = longest(meant(@hits.reject { |_, hit| part_of_name?(hit) }))
      @negated = negations
    end

    def values_found
      hits = @schema.settings.reject(&:quoted?).flat_map { |s| s.find(@plain).map { [s, _1] } }
      hits.reject { |_, hit| in_address?(hit.at, hit.stop) }
    end

    # The values that are meant as values. A word like "no" or "none" is one only for a setting
    # that the sentence names: "No newsletter, thanks." but not "No red theme, please." A filler
    # word like "on" is one when the sentence names its setting or gives another of its values,
    # when it's all there is, or when it stands out by its capitals: "Turn the tracking on." and
    # "We are based in the US.", but not "Send it on Sunday." or "Tell us more."
    def meant(hits)
      given = hits.select { |_, hit| own?(hit) }.map(&:first)
      hits.select { |s, hit| own?(hit) || @named.include?(s) || (filler?(hit) && (given.include?(s) || alone?(hit))) }
    end

    # A value that's read wherever it is: not a word like "no", and not a filler word, unless
    # that one stands out by its capitals.
    def own?(hit) = !negation?(hit) && (!filler?(hit) || capitals?(hit))

    def written(hit) = @plain[hit.at...hit.stop]

    def negation?(hit) = written(hit).match?(/\A#{NEGATION}\z/)

    def filler?(hit) = @schema.filler.include?(written(hit).downcase)

    # Whether a filler word of two letters or more stands out by its capitals: all in capitals, or
    # with the capital it's defined with, when that isn't just the capital of the sentence's first
    # word. Another word for a value ("May means 5.") isn't kept as it's defined: any capital does.
    def capitals?(hit)
      word = written(hit)
      return false if word.size < 2 || word == word.downcase

      defined = word == hit.value || NLtoYAML.fold(word) != NLtoYAML.fold(hit.value)
      word == word.upcase || (defined && @plain[0...hit.at].match?(/[[:alnum:]]/))
    end

    # Whether a value is all there is in the sentence.
    def alone?(hit) = !"#{@plain[0...hit.at]}#{@plain[hit.stop..]}".match?(/[[:alnum:]]/)

    # Whether these places are part of a web or email address, and not the whole of it.
    def in_address?(at, stop)
      @addresses.any? { _1.cover?(at) && _1.cover?(stop - 1) && stop - at < _1.size }
    end

    # Names inside a value of another setting aren't mentions: in "a tree with leaves", "with
    # leaves" is a state, and doesn't name the leaves.
    def unshadowed(mentions) = mentions.reject { |m| @hits.any? { |_, hit| inside?(m, hit) } }

    # A value inside a longer name isn't one: in "The text colour is navy.", the format isn't text.
    def part_of_name?(hit) = @said.any? { inside?(hit, _1) }

    # A value inside a longer value of another setting isn't read: stripes that are "white on
    # black" don't make the theme black. The longer one gives way when the sentence names only
    # the setting of a shorter one, as in "The theme is white on black."
    def longest(hits)
      by_length = hits.sort_by.with_index { |(_, hit), i| [hit.at - hit.stop, i] }
      by_length.each_with_object(hits.dup) do |(s, hit), kept|
        inside = kept.select { |_, h| inside?(h, hit) }
        about_shorter = !@named.include?(s) && inside.any? { @named.include?(_1.first) }
        kept.replace(kept - (about_shorter ? [[s, hit]] : inside))
      end
    end

    # The sentence with spaces in place of these values.
    def without(hits)
      hits.each_with_object(@plain.dup) { |hit, text| text[hit.at...hit.stop] = " " * (hit.stop - hit.at) }
    end

    # Whether a name or a value takes part of the place of another one, and not all of it.
    def inside?(inner, outer)
      outer.at <= inner.at && inner.stop <= outer.stop && inner.stop - inner.at < outer.stop - outer.at
    end

    # What each negation covers, up to the end of its clause. A negation that's a value itself,
    # like "none" for a border that's named, isn't one, nor is the "not" of a name like "do not
    # disturb mode".
    def negations
      ends = clause_starts
      @plain.to_enum(:scan, NEGATION).filter_map do
        m = Regexp.last_match
        next if in_address?(m.begin(0), m.end(0))
        next if (@hits.map(&:last) + @said).any? { _1.at <= m.begin(0) && m.end(0) <= _1.stop }

        stop = [@plain.index(CLAUSE_END, m.end(0)), *ends.select { _1 >= m.end(0) }].compact.min
        m.begin(0)...(name_after(m.end(0))&.stop || stop || @plain.size)
      end
    end

    # The name right after a negation, which is all it covers then: in "No border and a green
    # theme.", green isn't turned down.
    def name_after(at) = @said.find { _1.at >= at && @plain[at..._1.at].match?(/\A\s*(?:(?:the|an?|any)\s+)?\z/i) }

    # Whether a negated verb starts here. It doesn't when its first word has a capital letter,
    # which starts a new line of the request, or when its "not" is part of a name or of a value,
    # like that of "do not disturb mode".
    def verb_at?(at, pattern)
      rest = @plain[at..]
      m = rest.match(pattern)
      !m.nil? && !rest.match?(NEW_LINE) && @negated.any? { (at...(at + m.end(0))).cover?(_1.begin) }
    end

    # Whether a verb in full turns down the value before it. It does when no other value of
    # these settings is next to it. After two values joined by "and" or "or", which of the two is
    # meant is asked: "Monday or Tuesday will not work." And with another one after the verb, the
    # "not" is about that one: "Red cannot replace blue."
    def turned_down_in_full?(hit, settings)
      return false unless verb_at?(hit.stop, REJECTED_IN_FULL)

      scope = @negated.find { _1.begin >= hit.stop }
      @hits.none? do |s, h|
        settings.include?(s) && ((h.stop <= hit.at && @plain[h.stop...hit.at].match?(LISTED)) || scope.cover?(h.at))
      end
    end

    # Where a clause about a setting starts after "and" or "or": in "I don't want a red theme and
    # the border should be thin.", "not" doesn't reach the border.
    def clause_starts
      @said.select { @plain[_1.stop..].match?(VERB) }.filter_map { @plain[0..._1.at].rindex(JOINED) }
    end

    def mention_of(s) = @said.find { _1.settings.include?(s) }

    # How far a name is from a value or a quote: the words and the commas between them, but for
    # those that link the two, so that "the title is" is nearer than ", the title".
    def gap(mention, range) = between(mention, range).scan(/#{WORD}|[,;]/).count { !LINKS.include?(_1.downcase) }

    # Whether a clause ends between a name and a value or a quote. A name in the same clause is
    # nearer, however many words away: in `Subjects start with "[LPJ]" and the sender name is…`.
    def apart?(mention, range) = between(mention, range).match?(/[,;]|\b(?:and|but|or|so|then)\b/i)

    def between(mention, range)
      (mention.at < range.begin ? @plain[mention.stop...range.begin] : @plain[range.end...mention.at]).to_s
    end

    # Not a filler word, a negation or the name of a setting.
    def value_word?(word)
      !@schema.filler.include?(word.downcase) && !word.match?(NEGATION) && @schema.mentions(word).empty?
    end
  end
  private_constant :Sentence
end
