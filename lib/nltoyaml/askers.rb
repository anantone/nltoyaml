module NLtoYAML
  # Answers a {Reader}'s questions from saved {Answers} only, and never asks (the --no-questions option).
  # Any object with #choose and #text can stand in for it.
  class NoAsker
    # @param answers [Answers, nil]
    def initialize(answers: nil)
      @answers = answers
    end

    # Picks one of several options.
    #
    # @param sentence [String] the sentence being read
    # @param prompt [String] the question
    # @param options [Array<String>]
    # @return [Integer, nil] the index of the option picked, or nil if there's no answer
    def choose(sentence, prompt, options)
      saved = @answers&.recall(sentence, prompt)
      index = pick(options, saved) unless saved.nil?
      index ||= typed(options, saved)
      if index
        @answers.remember(sentence, prompt, options[index])
      else
        @answers&.leave_open(sentence, prompt, options, rejected: saved)
      end
      index
    end

    # Asks for some text.
    #
    # @param sentence [String] the sentence being read
    # @param prompt [String] the question
    # @return [String, nil] the text, or nil if there's no answer
    def text(sentence, prompt)
      saved = @typed || (@answers ? @answers.recall(sentence, prompt).to_s.strip : "")
      @typed = nil
      if saved.empty?
        @answers&.leave_open(sentence, prompt, nil)
        return
      end
      @answers.remember(sentence, prompt, saved)
      saved
    end

    # Notes the answer taken by default for a question that had none, so it's saved as an answer
    # that can be changed, not as an open question. A saved answer that fits no choice isn't
    # replaced: the question stays open.
    #
    # @return [String, false] the answer noted, or false if the question stays open
    def settled(sentence, prompt, answer)
      return false if @answers&.rejected?(sentence, prompt)

      @answers&.remember(sentence, prompt, answer)
      answer
    end

    private

    # A saved answer that isn't one of the choices is the text itself, when typing is a choice.
    # It's kept for the question that asks for the text, which comes next.
    def typed(options, saved)
      text = saved.to_s.strip
      index = options.index(TYPE_IT)
      return if text.empty? || index.nil?

      @typed = text
      index
    end

    # @return [Integer, nil] the option an answer names, by its text (in any case) or by the
    #   number or letter it's shown with
    def pick(options, answer)
      text = NLtoYAML.normalize(answer.to_s.delete("\"“”"))
      options.index { NLtoYAML.normalize(_1.delete("\"“”")) == text } ||
        NLtoYAML.marks(options).index(text.sub(/\A0+(?=\d)/, ""))
    end
  end

  # Asks on the terminal, unless a saved answer already covers the question.
  class TerminalAsker < NoAsker
    # @param input [IO] where answers are typed
    # @param out [IO] where questions are shown
    # @param answers [Answers, nil]
    def initialize(input: $stdin, out: $stdout, answers: nil)
      super(answers:)
      @input = input
      @out = out
      @current = nil
    end

    # (see NoAsker#choose)
    def choose(sentence, prompt, options)
      introduce(sentence)
      @out.puts "   #{prompt}"
      if (index = super)
        @out.puts "   > #{options[index]} (saved answer)"
        return index
      end
      marks = NLtoYAML.marks(options)
      marks.zip(options) { |mark, option| @out.puts "     #{mark}) #{option}" }
      loop do
        @out.print "   > "
        answer = read_line or return nil
        if (index = pick(options, answer))
          @answers&.remember(sentence, prompt, options[index])
          return index
        end
        @out.puts "   Type a #{marks.first == "a" ? "letter" : "number"} from #{marks.first} to #{marks.last}."
      end
    end

    # (see NoAsker#text)
    def text(sentence, prompt)
      introduce(sentence)
      if (saved = super)
        @out.puts "   #{prompt} #{saved} (saved answer)"
        return saved
      end
      @out.print "   #{prompt} "
      answer = read_line
      @answers&.remember(sentence, prompt, answer) unless answer.nil? || answer.empty?
      answer
    end

    private

    def read_line
      line = @input.gets&.strip
      @out.puts line if line && !@input.tty?
      line
    end

    def introduce(sentence)
      return if @current.equal?(sentence)

      @current = sentence
      @out.puts "?? #{sentence}"
    end
  end
end
