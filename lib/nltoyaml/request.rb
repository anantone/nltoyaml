module NLtoYAML
  class Request
    attr_reader :results, :config, :notes

    def initialize(schema, asker = NoAsker.new)
      @schema = schema
      @asker = asker
      @reader = Reader.new(schema, asker)
      @results = []
      @config = {}
      @notes = {}
    end

    def read(markdown)
      Markdown.sentences(markdown).each do |sentence|
        result = @reader.read(sentence)
        merge(result) if result.ok?
        @results << result
        yield result if block_given?
      end
      @notes.compact!
      self
    end

    def problems = results.reject(&:ok?)

    def skipped = results.select(&:skipped)

    private

    def merge(result)
      result.settings.to_a.each do |key, value|
        earlier = @config[key]
        changed = !earlier.nil? && earlier != value
        if changed && keep_earlier?(result.sentence, key, earlier, value)
          result.settings.delete(key)
          result.notes.delete(key)
          result.kept[key] = earlier
          next
        end
        result.overrides << key if changed
        @config[key] = value
        @notes[key] = result.notes[key]
      end
    end

    def keep_earlier?(sentence, key, earlier, value)
      setting = @schema[key]
      show = ->(v) { setting.quoted? ? %("#{v}") : v }
      prompt = "The #{setting.phrase} was #{show[earlier]} earlier. Which one do you want?"
      @asker.choose(sentence, prompt, ["#{show[value]} (new)", "#{show[earlier]} (earlier)"]) == 1
    end
  end
end
