module NLtoYAML
  class Answers
    def initialize(path)
      @path = path
      @saved = File.exist?(path) ? YAML.safe_load_file(path) || {} : {}
      raise Error, "#{path} should map sentences to their answers" unless @saved.is_a?(Hash)

      @used = {}
    end

    def recall(sentence, prompt)
      entry = @saved[sentence]
      entry[prompt] if entry.is_a?(Hash)
    end

    def remember(sentence, prompt, answer)
      (@used[sentence] ||= {})[prompt] = answer
    end

    def save
      File.write(@path, @used.to_yaml) if @used.any? || File.exist?(@path)
    end
  end
end
