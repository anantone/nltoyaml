module NLtoYAML
  class NoAsker
    def initialize(answers: nil)
      @answers = answers
    end

    def choose(sentence, prompt, options)
      saved = @answers&.recall(sentence, prompt)
      index = options.index(saved) if saved
      @answers&.remember(sentence, prompt, saved) if index
      index
    end

    def text(sentence, prompt)
      saved = @answers&.recall(sentence, prompt)
      @answers&.remember(sentence, prompt, saved) if saved
      saved
    end
  end

  class TerminalAsker < NoAsker
    def initialize(input: $stdin, out: $stdout, answers: nil)
      super(answers:)
      @input = input
      @out = out
      @current = nil
    end

    def choose(sentence, prompt, options)
      introduce(sentence)
      @out.puts "   #{prompt}"
      if (index = super)
        @out.puts "   > #{options[index]} (saved answer)"
        return index
      end
      options.each_with_index { |option, i| @out.puts "     #{i + 1}) #{option}" }
      loop do
        @out.print "   > "
        answer = read_line or return nil
        index = if answer.match?(/\A\d+\z/) then answer.to_i - 1
                else options.index { NLtoYAML.normalize(_1.delete("\"“”")) == NLtoYAML.normalize(answer) }
                end
        if index&.between?(0, options.size - 1)
          @answers&.remember(sentence, prompt, options[index])
          return index
        end
        @out.puts "   Type a number from 1 to #{options.size}."
      end
    end

    def text(sentence, prompt)
      introduce(sentence)
      if (saved = super)
        @out.puts "   #{prompt} #{saved} (saved answer)"
        return saved
      end
      @out.print "   #{prompt} "
      answer = read_line
      @answers&.remember(sentence, prompt, answer) if answer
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
