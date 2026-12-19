module NLtoYAML
  # Reads a whole request, one sentence at a time.
  #
  # When a later sentence changes a setting, it asks which value to keep; a setting that takes a
  # list gathers the values of every sentence instead. Once every sentence is read, a setting that
  # belongs to a choice ("a forked tongue" for a dragon) makes that choice if no other one was
  # made, and asks when another one was. Defaults then fill in what the request didn't mention.
  class Request
    # @return [Array<Reader::Result>] one per sentence
    attr_reader :results
    # @return [Hash{String => Object}] the values read, by setting key ("animal", "dragon.tongue")
    attr_reader :values
    # @return [Hash{String => String}] for values read as a plain shade, what was written (like "light green")
    attr_reader :notes
    # @return [Hash{String => String}] for a choice made because a setting that belongs to it was
    #   given, the key of that setting: {"animal" => "dragon.tongue"}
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
      settle_choices
      fill_defaults
      settle_rules
      @values = @schema.settings.filter_map { |s| [s.key, @values[s.key]] if @values.key?(s.key) }.to_h
      @notes.compact!
      self
    end

    # @return [Hash] the settings, ready for YAML; those that belong to a choice go under it:
    #   {"animal" => "dragon", "dragon" => {"tongue" => "forked"}}
    def config
      @values.each_with_object({}) do |(key, value), config|
        *parents, last = @schema[key].path
        parents.inject(config) { |level, part| level[part] ||= {} }[last] = value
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
      if changed && keep_earlier?(result.sentence, key, earlier, value)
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

    def keep_earlier?(sentence, key, earlier, value)
      setting = @schema[key]
      show = ->(v) { setting.quoted? ? %("#{v}") : v }
      prompt = "The #{setting.label} was #{show[earlier]} earlier. Which one do you want?"
      options = ["#{show[value]} (new)", "#{show[earlier]} (earlier)"]
      index = @asker.choose(sentence, prompt, options)
      return index == 1 if index

      # No answer: the new value wins, and an asker that keeps answers can say so.
      @asker.settled(sentence, prompt, options.first) if @asker.respond_to?(:settled)
      false
    end

    # Settings that belong to a choice, deepest first, until nothing changes.
    def settle_choices
      asked = []
      loop do
        before = @values.dup
        @schema.settings.reverse.select { _1.only && @values.key?(_1.key) }.each { settle(_1, asked) }
        break if @values == before
      end
    end

    def settle(s, asked)
      owner_key, value = s.owner
      current = @values[owner_key]
      if current.nil?
        @values[owner_key] = value
        @implied[owner_key] = s.key
      elsif current != value && !asked.include?(s.key)
        asked << s.key
        ask_choice(s, owner_key, value, current)
      end
    end

    def ask_choice(s, owner_key, value, current)
      result = @set_by[s.key]
      prompt = "The #{s.phrase} is only for #{value}, but the #{@schema[owner_key].label} is #{current}. " \
               "Which do you want?"
      options = ["#{current}, without the #{s.phrase}", "#{value}, #{given(s)}"]
      case ask(result, prompt, options)
      when 0 then @values.delete(s.key)
      when 1 then @values[owner_key] = value
      end
    end

    # Asks about a value a sentence set. With no answer, the question goes on that sentence.
    #
    # @return [Integer, nil] the index of the option picked
    def ask(result, prompt, options)
      index = @asker.choose(result.sentence, prompt, options)
      result.problems << Reader::Question.new(prompt, options) if index.nil?
      index
    end

    # The value given, with the setting's name: "red leaves", "fire and air powers".
    def given(s)
      value = @values[s.key]
      return %(#{s.phrase} "#{value}") if s.quoted?

      "#{NLtoYAML.listing(Array(value), "and")} #{s.phrase}"
    end

    def fill_defaults
      @schema.settings.each do |s|
        next if s.default.nil? || @values.key?(s.key)
        next if s.only && @values[s.owner.first] != s.owner.last

        @values[s.key] = s.default
        @defaulted << s.key
      end
    end

    # Rules like "A leafless tree has no leaves." A default that breaks one gives way: a default
    # value of the leaves goes, and a default state changes when it has just one other value.
    # Otherwise, it asks.
    def settle_rules
      @schema.settings.each do |s|
        (s.never || {}).each do |owner_key, excluded|
          next unless @values.key?(s.key) && excluded.include?(@values[owner_key])

          break_rule(s, owner_key, excluded)
        end
      end
    end

    def break_rule(s, owner_key, excluded)
      others = @schema[owner_key].choices - excluded
      if @defaulted.include?(s.key)
        @values.delete(s.key)
        @defaulted.delete(s.key)
      elsif @defaulted.include?(owner_key) && others.size == 1
        @values[owner_key] = others.first
        @defaulted.delete(owner_key)
        @implied[owner_key] = s.key
      else
        ask_rule(s, owner_key, others)
      end
    end

    def ask_rule(s, owner_key, others)
      current = @values[owner_key]
      result = @set_by[s.key] || @set_by[owner_key]
      prompt = "The #{@schema[owner_key].label} is #{current}, which has no #{s.label}. Which do you want?"
      options = ["#{current}, without the #{s.label}"] + others.map { "#{_1}, #{given(s)}" }
      case (index = ask(result, prompt, options))
      when nil then nil
      when 0 then @values.delete(s.key)
      else @values[owner_key] = others[index - 1]
      end
    end
  end
end
