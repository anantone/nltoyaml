module NLtoYAML
  # Answers kept in a YAML file so a later run can replay them (the --answers option).
  #
  # Questions left open are written to the file too, with their choices, so someone can answer
  # them there and run nltoyaml again.
  class Answers
    Entry = Struct.new(:answer, :choices, :rejected)
    private_constant :Entry

    # @param path [String] the YAML file; it doesn't have to exist yet
    # @raise [Error] if the file doesn't map sentences to answers
    def initialize(path)
      @path = path
      @saved = File.exist?(path) ? YAML.safe_load_file(path) || {} : {}
      raise Error, "#{path} should map sentences to their answers" unless @saved.is_a?(Hash)

      @entries = {}
    end

    # @return [String, Integer, nil] the saved answer to this question about this sentence
    def recall(sentence, prompt)
      entry = @saved[sentence]
      entry[prompt] if entry.is_a?(Hash)
    end

    # Notes an answer used in this run.
    def remember(sentence, prompt, answer)
      (@entries[sentence] ||= {})[prompt] = Entry.new(answer)
    end

    # Notes a question left without an answer in this run.
    #
    # @param choices [Array<String>, nil] the possible answers, or nil when any text will do
    # @param rejected [Object, nil] a saved answer that didn't fit
    def leave_open(sentence, prompt, choices, rejected: nil)
      (@entries[sentence] ||= {})[prompt] = Entry.new(nil, choices, rejected)
    end

    # @return [Integer] how many questions were left open in this run
    def open_count = @entries.values.sum { |questions| questions.values.count { _1.answer.nil? } }

    # Writes the answers used in this run and the questions left open. Answers that weren't
    # used are dropped.
    def save
      return unless @entries.any? || File.exist?(@path)

      File.write(@path, to_s)
    end

    # @return [String] the file's content
    def to_s
      lines = ["# Answers to nltoyaml's questions, by sentence."]
      if open_count.positive?
        lines << "# Questions with no answer yet are waiting for one: write one of the choices, or its"
        lines << "# number, after the colon. Then run the same nltoyaml command again."
      end
      @entries.each do |sentence, questions|
        lines << "" << "#{scalar(sentence)}:"
        questions.each { |prompt, entry| lines.concat(entry_lines(prompt, entry)) }
      end
      "#{lines.join("\n")}\n"
    end

    private

    def entry_lines(prompt, entry)
      return ["  #{scalar(prompt)}: #{scalar(entry.answer)}"] unless entry.answer.nil?

      notes = []
      notes << "  # #{scalar(entry.rejected)} isn't one of the choices." unless entry.rejected.nil?
      if entry.choices
        notes << "  # Choices:"
        entry.choices.each.with_index(1) do |choice, i|
          notes << "  #   #{i}) #{choice}#{" (or write the text itself as the answer)" if choice == TYPE_IT}"
        end
      else
        notes << "  # Type the answer."
      end
      notes << "  #{scalar(prompt)}:"
    end

    def scalar(value) = Psych.dump(value.to_s, line_width: -1).delete_prefix("--- ").chomp
  end
end
