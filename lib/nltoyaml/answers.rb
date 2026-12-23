module NLtoYAML
  # Answers kept in a YAML file so a later run can replay them (the --answers option).
  #
  # Questions left open are written to the file too, with their choices, so someone can answer
  # them there and run nltoyaml again. An answer is read as it's written, whatever YAML would
  # make of it: yes, 2026-12-25 and Issue #5: the sequel are all plain text.
  class Answers
    Entry = Struct.new(:answer, :choices, :rejected)
    IN_QUOTES = /"(?:[^"\\]|\\.)*"|'(?:[^']|'')*'/
    # A line of the file: a sentence or, indented under it, a question and its answer.
    LINE = /\A(?<indent>\s*)(?<key>#{IN_QUOTES}|.+?)\s*:(?:\s+(?<answer>.*))?\z/
    private_constant :Entry, :IN_QUOTES, :LINE

    # @param path [String] the YAML file; it doesn't have to exist yet
    # @raise [Error] if a line of the file is neither a sentence nor a question
    def initialize(path)
      @path = path
      @saved = File.exist?(path) ? read : {}
      @entries = {}
    end

    # @return [String, nil] the saved answer to this question about this sentence
    def recall(sentence, prompt)
      answer = @saved.dig(sentence, prompt)
      answer unless answer.to_s.empty?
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

    # @return [Boolean] true if the question was left open in this run with a saved answer that didn't fit
    def rejected?(sentence, prompt) = !@entries.dig(sentence, prompt)&.rejected.nil?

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
        lines << "# Questions with no answer yet are waiting for one: write one of the choices, or the"
        lines << "# number or letter before it, after the colon. Then run the same nltoyaml command again."
      end
      @entries.each do |sentence, questions|
        lines << "" << "#{scalar(sentence)}:"
        questions.each { |prompt, entry| lines.concat(entry_lines(prompt, entry)) }
      end
      "#{lines.join("\n")}\n"
    end

    private

    def read
      questions = nil
      NLtoYAML.read_file(@path).each_line(chomp: true).with_index(1).with_object({}) do |(line, number), saved|
        next if line.strip.empty? || line.lstrip.start_with?("#") || line.rstrip == "---"

        m = LINE.match(line.rstrip)
        if m && m[:indent].empty? then questions = saved[text(m[:key])] = {}
        elsif m && questions then questions[text(m[:key])] = text(m[:answer].to_s)
        else raise Error, "#{@path}, line #{number}: expected a sentence or a question, then a colon"
        end
      end
    end

    # What a sentence, a question or an answer says: without its quotes, if it's all in quotes.
    def text(scalar)
      scalar.match?(/\A#{IN_QUOTES}\z/) ? YAML.safe_load(scalar).to_s : scalar
    rescue Psych::SyntaxError
      scalar[1..-2]
    end

    def entry_lines(prompt, entry)
      return ["  #{scalar(prompt)}: #{scalar(entry.answer)}"] unless entry.answer.nil?

      notes = []
      notes << "  # #{scalar(entry.rejected)} isn't one of the choices." unless entry.rejected.nil?
      if entry.choices
        notes << "  # Choices:"
        NLtoYAML.marks(entry.choices).zip(entry.choices) do |mark, choice|
          notes << "  #   #{mark}) #{choice}#{" (or write the text itself as the answer)" if choice == TYPE_IT}"
        end
      else
        notes << "  # Type the answer."
      end
      notes << "  #{scalar(prompt)}:"
    end

    # The text as YAML would write it, on one line. Where YAML would add a tag (for "<<"), quotes do.
    def scalar(value)
      text = Psych.dump(value.to_s, line_width: -1).delete_prefix("--- ").chomp
      text.start_with?("!") ? "'#{value.to_s.gsub("'", "''")}'" : text
    end
  end
end
