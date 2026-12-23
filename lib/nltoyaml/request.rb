module NLtoYAML
  # Reads a whole request, one sentence at a time.
  #
  # When a later sentence changes a setting, it asks which value to keep; a setting that takes a
  # list gathers the values of every sentence instead. Once every sentence is read, a setting that
  # belongs to a choice ("a forked tongue" for a dragon) makes that choice if no other one was
  # made, and asks when another one was. Defaults fill in what the request didn't mention, and
  # rules ("A leafless tree has no leaves.") ask when they're broken.
  class Request
    # @return [Array<Reader::Result>] one per sentence
    attr_reader :results
    # @return [Hash{String => Object}] the values read, by setting key ("animal", "dragon.tongue")
    attr_reader :values
    # @return [Hash{String => String}] for values read as a plain shade, what was written (like "light green")
    attr_reader :notes
    # @return [Hash{String => String}] for a choice made because a setting that belongs to it was
    #   given, the key of that setting: `{"animal" => "dragon.tongue"}`
    attr_reader :implied
    # @return [Array<String>] the keys of the values that come from defaults
    attr_reader :defaulted

    # @param schema [Schema]
    # @param asker [NoAsker] answers the questions an unclear sentence raises
    def initialize(schema, asker = NoAsker.new)
      @schema = schema
      @asker = asker
      @reader = Reader.new(schema, asker)
      @results = []
      @values = {}
      @notes = {}
      @implied = {}
      @defaulted = []
      @set_by = {}
      @asked = []
    end

    # @param markdown [String] the request
    # @yieldparam result [Reader::Result] each sentence, as soon as it's read
    # @return [self]
    def read(markdown)
      Markdown.sentences(markdown).each do |sentence|
        result = @reader.read(sentence, @values)
        merge(result) if result.ok?
        @results << result
        yield result if block_given?
      end
      settle
      self
    end

    # @return [Hash] the settings, ready for YAML. Those that belong to a choice go under it:
    #   `{"animal" => "dragon", "dragon" => {"tongue" => "forked"}}`. A setting whose values are all
    #   numbers gives a number (`{"columns" => 2}`), and one whose values are true and false gives
    #   true or false; any other value is the text it is in {#values}.
    def config
      @values.each_with_object({}) do |(key, value), config|
        setting = @schema[key]
        *parents, last = setting.path
        parents.inject(config) { |level, part| level[part] ||= {} }[last] = setting.typed(value)
      end
    end

    # @return [Array<Reader::Result>] the sentences that still need an answer
    def problems = results.reject(&:ok?)

    # @return [Array<Reader::Result>] the sentences with nothing to set
    def skipped = results.select(&:skipped)

    private

    def merge(result)
      result.removed.each { |key, gone| remove(key, gone) }
      result.settings.to_a.each do |key, value|
        @set_by[key] = result
        next @values[key] = (Array(@values[key]) + value).uniq if @schema[key].many?

        merge_value(result, key, value)
      end
    end

    def merge_value(result, key, value)
      earlier = @values[key]
      changed = !earlier.nil? && earlier != value
      if changed && keep_earlier?(result, key, earlier, value)
        result.settings.delete(key)
        result.notes.delete(key)
        result.kept[key] = earlier
        return
      end
      result.overrides << key if changed
      @values[key] = value
      @notes[key] = result.notes[key]
    end

    def remove(key, gone)
      return unless @values.key?(key)

      @values[key] -= gone
      @values.delete(key) if @values[key].empty?
    end

    def keep_earlier?(result, key, earlier, value)
      setting = @schema[key]
      show = ->(v) { setting.quoted? ? %("#{v}") : v }
      prompt = "The #{setting.label} #{setting.plural? ? "were" : "was"} #{show[earlier]} earlier. " \
               "Which one do you want?"
      options = ["#{show[value]} (new)", "#{show[earlier]} (earlier)"]
      index = @asker.choose(result.sentence, prompt, options)
      return index == 1 if index

      # No answer: the new value wins, and an asker that keeps answers can say so. It says no when
      # an answer was given that fits neither choice: the question stays open, with the earlier value.
      open = @asker.respond_to?(:settled) && @asker.settled(result.sentence, prompt, options.first) == false
      result.problems << Reader::Question.new(prompt, options) if open
      open
    end

    # Once every sentence is read: makes the choices that the settings given belong to, fills in
    # the defaults and applies the rules, until there's nothing left to settle, as each of these
    # can call for another. It stops at a question left without an answer. A question is asked
    # once: a setting that's still in the way after that goes.
    def settle
      loop do
        open = questions
        settle_choices
        fill_defaults
        settle_rules
        break if questions > open || @schema.settings.none? { unsettled?(_1) }
      end
      tidy
    end

    def questions = @results.sum { _1.problems.size }

    def unsettled?(s) = unchosen?(s) || default_missing?(s) || (@values.key?(s.key) && rules_broken(s).any?)

    # Settings that belong to a choice that isn't made, deepest first. The choice is made if it's
    # open: nothing is chosen yet, or it's a list, to add to.
    def settle_choices
      @schema.settings.reverse_each do |s|
        next unless unchosen?(s)

        owner = @schema[s.owner.first]
        open = owner.many? || !@values.key?(owner.key)
        if default?(s.key) || (!open && asked?(s, owner)) then drop(s.key)
        elsif open then make_choice(s, owner)
        else ask_choice(s, owner)
        end
      end
    end

    def make_choice(s, owner)
      value = s.owner.last
      imply(owner.key, owner.many? ? Array(@values[owner.key]) | [value] : value, s)
    end

    def ask_choice(s, owner)
      value = s.owner.last
      current = @values[owner.key]
      prompt = "The #{s.phrase} #{s.be} only for #{value}, but the #{owner.label} #{owner.be} #{current}. " \
               "Which do you want?"
      case ask(s, owner, prompt, ["#{current}, without the #{s.phrase}", "#{value}, #{given(s)}"])
      when 0 then drop(s.key)
      when 1 then choose(owner.key, value, s)
      end
    end

    # One at a time, as a default can be against the next one's rule: first those of the settings
    # that have no rule, so that it's the setting with the rule that goes without.
    def fill_defaults
      @schema.settings.partition { _1.never.nil? }.flatten.each do |s|
        next unless default_missing?(s)

        @values[s.key] = s.default
        @defaulted |= [s.key]
      end
    end

    # Whether s should get its default: it isn't given, the choice it belongs to is made, and the
    # default breaks no rule, of its own or of another setting that has its default.
    def default_missing?(s)
      !s.default.nil? && !@values.key?(s.key) && (s.only.nil? || chosen?(s)) && rules_broken(s).empty? &&
        @defaulted.none? { |key| default?(key) && @schema[key].never&.dig(s.key)&.include?(s.default) }
    end

    # Rules like "A leafless tree has no leaves." A default that breaks one gives way: a default
    # value of the leaves goes, and a default state changes when it has just one other value.
    # Otherwise, it asks.
    def settle_rules
      @schema.settings.each do |s|
        other, allowed = rules_broken(s).first if @values.key?(s.key)
        if other.nil? then next
        elsif default?(s.key) || asked?(s, other) then drop(s.key)
        elsif default?(other.key) && allowed.size == 1 then imply(other.key, allowed.first, s)
        else ask_rule(s, other, allowed)
        end
      end
    end

    # The settings whose value s can't go with, each with the values that it could go with.
    def rules_broken(s)
      (s.never || {}).filter_map do |key, excluded|
        [@schema[key], @schema[key].choices - excluded] if excluded.include?(@values[key])
      end
    end

    def ask_rule(s, other, allowed)
      current = @values[other.key]
      prompt = "The #{other.label} #{other.be} #{current}, which has no #{s.label}. Which do you want?"
      options = ["#{current}, without the #{s.label}"] + allowed.map { "#{_1}, #{given(s)}" }
      index = ask(s, other, prompt, options)
      if index&.zero? then drop(s.key)
      elsif index then choose(other.key, allowed[index - 1], s)
      end
    end

    # Asks about a setting that doesn't go with another one. With no answer, the question goes on
    # the sentence that gave the setting.
    #
    # @return [Integer, nil] the index of the option picked
    def ask(s, other, prompt, options)
      @asked << [s.key, other.key]
      result = @set_by[s.key]
      index = @asker.choose(result.sentence, prompt, options)
      result.problems << Reader::Question.new(prompt, options) if index.nil?
      index
    end

    def asked?(s, other) = @asked.include?([s.key, other.key])

    # The value given, with the setting's name: "red leaves", "fire and air powers".
    def given(s)
      value = @values[s.key]
      return %(#{s.phrase} "#{value}") if s.quoted?

      "#{NLtoYAML.listing(Array(value), "and")} #{s.phrase}"
    end

    # Whether the choice that s belongs to is the one made.
    def chosen?(s) = Array(@values[s.owner.first]).include?(s.owner.last)

    # Whether s is given without the choice it belongs to.
    def unchosen?(s) = s.only && @values.key?(s.key) && !chosen?(s)

    # Whether a setting has its default value, which gives way to what's asked for.
    def default?(key) = @defaulted.include?(key) && @values[key] == @schema[key].default

    # A value that follows from the setting s: the choice it belongs to, or the only one its rule allows.
    def imply(key, value, s)
      @values[key] = value
      @implied[key] = s.key
      @set_by[key] = @set_by[s.key]
    end

    # A value picked in an answer about the setting s.
    def choose(key, value, s)
      @values[key] = value
      @set_by[key] = @set_by[s.key]
      @implied.delete(key)
      @defaulted.delete(key)
    end

    # Takes a setting out, with the settings that belong to its choices.
    def drop(key)
      @values.delete(key)
      @schema.settings.each { drop(_1.key) if _1.owner&.first == key && @values.key?(_1.key) }
    end

    # Only the branch of the choice made stays (with a zebra, no dragon's tongue), in the order
    # of the settings.
    def tidy
      @schema.settings.each { drop(_1.key) if unchosen?(_1) }
      @values = @values.slice(*@schema.settings.map(&:key))
      @notes = @notes.compact.slice(*@values.keys)
      @implied = @implied.slice(*@values.keys).select { |_, by| @values.key?(by) }
      @defaulted = @defaulted.select { default?(_1) }
    end
  end
end
