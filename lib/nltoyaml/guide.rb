module NLtoYAML
  # Writes a guide for the people who write requests: what they can ask for, and an example
  # request (the `nltoyaml guide` command).
  module Guide
    # @param schema [Schema]
    # @return [String] the guide, in Markdown
    def self.markdown(schema)
      lines = ["# What you can ask for", "",
               "Write what you want in plain sentences, in a text or Markdown file. Mention only what you",
               "care about."]
      example = example(schema)
      lines.push("", "For example:", "", *example.map { "    #{_1}" }) if example.any?
      schema.settings.each { lines.push("", *section(schema, _1)) }
      lines.push("", "If a sentence could mean two things, you'll be asked which one you meant.")
      "#{lines.join("\n")}\n"
    end

    def self.section(schema, s)
      lines = ["## #{s.label[0].upcase}#{s.label[1..]}", "", *limits(schema, s), *values(s)]
      others = s.names - [s.phrase]
      lines << "Other words for it: #{NLtoYAML.listing(others)}." if others.any?
      lines << "If you don't say: #{NLtoYAML.listing(Array(s.default), "and")}." unless s.default.nil?
      lines.each_with_index.map { |line, i| i < 2 ? line : "- #{line}" }
    end

    # When it can be set: for one choice of another setting, or not for some values of one.
    def self.limits(schema, s)
      rules = (s.never || {}).map do |key, values|
        "Not when the #{schema[key].label} #{schema[key].be} #{NLtoYAML.listing(values)}."
      end
      return rules unless s.only

      owner = schema[s.owner.first]
      ["Only when the #{owner.label} #{owner.many? ? "include" : owner.be} #{s.owner.last}.", *rules]
    end

    def self.values(s)
      return ["Any text, in quotes: #{sentence(s, sample_text(s))}"] if s.quoted?

      lines = ["#{s.many? ? "Choose one or more of" : "Choose from"} #{NLtoYAML.listing(s.choices)}."]
      s.values.each_pair do |word, value|
        lines << "#{%("#{word}")} also means #{value}." unless word == NLtoYAML.normalize(value)
      end
      first = s.choices.first
      lines << %(Shades like "dark #{first}" are fine: they're read as plain #{first}.) if s.qualifiers
      lines
    end

    # One sentence per setting, for one consistent request: of the settings that belong to a
    # choice, only those of the choice the example makes. Kept only if it all reads back with no
    # question.
    def self.example(schema)
      picked = {}
      sentences = schema.settings.filter_map do |s|
        next if s.only && !Array(picked[s.owner.first]).include?(s.owner.last)
        next if s.never&.any? { |key, values| values.include?(picked[key]) }

        picked[s.key] = sample(s)
        sentence(s, picked[s.key])
      end
      return [] unless reads?(schema, sentences)

      sentences.select { reads?(schema, [_1]) }
    end

    def self.sample(s)
      return sample_text(s) if s.quoted?

      s.many? ? s.choices.first(2) : s.choices.first
    end

    def self.sentence(s, value)
      verb = s.many? || s.plural? ? "are" : "is"
      shown = s.quoted? ? %("#{value}") : NLtoYAML.listing(Array(value), "and")
      "The #{s.label} #{verb} #{shown}."
    end

    def self.reads?(schema, sentences) = Request.new(schema).read(sentences.join("\n")).problems.empty?

    def self.sample_text(s) = "My #{s.phrase}"

    private_class_method :section, :limits, :values, :example, :sample, :sentence, :reads?, :sample_text
  end
end
