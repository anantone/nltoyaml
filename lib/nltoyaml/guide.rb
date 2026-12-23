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
    # choice, only those of the choice the example makes. A sentence is left out if it doesn't
    # read back as what it says, on its own or after the others.
    def self.example(schema)
      picked = {}
      schema.settings.each do |s|
        next if s.only && !Array(picked[s.owner.first]).include?(s.owner.last)
        next if s.never&.any? { |key, values| values.include?(picked[key]) }

        picked[s.key] = sample(s)
      end
      picked = together(schema, picked) unless reads?(schema, picked)
      picked.select { |key, value| reads?(schema, { key => value }) }.map { |key, value| sentence(schema[key], value) }
    end

    # The values that still read back right as each one is added to those before it.
    def self.together(schema, picked)
      picked.each_with_object({}) { |(key, value), kept| kept[key] = value if reads?(schema, kept.merge(key => value)) }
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

    # Whether these values, written as the example's sentences, are read back as the same values.
    def self.reads?(schema, picked)
      text = picked.map { |key, value| sentence(schema[key], value) }.join("\n")
      request = Request.new(schema).read(text)
      request.problems.empty? && picked.all? { |key, value| request.values[key] == value }
    end

    def self.sample_text(s) = "My #{s.phrase}"

    private_class_method :section, :limits, :values, :example, :together, :sample, :sentence, :reads?,
                         :sample_text
  end
end
