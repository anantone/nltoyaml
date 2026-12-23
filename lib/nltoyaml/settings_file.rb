require "prism"

module NLtoYAML
  # Reads a ready settings file (.rb), like the ones `nltoyaml define` writes.
  #
  # The file is parsed, never run. Only SETTINGS and FILLER are read, and they may hold only plain
  # values: strings, numbers, lists, hashes, words([...]) and constants holding those. Anything
  # else in the file, like methods or a script part, is ignored.
  module SettingsFile
    OPTIONS = %i[names values synonyms shades many default only never say].freeze
    private_constant :OPTIONS

    # @param path [String]
    # @return [Schema]
    # @raise [Error] if the file isn't valid Ruby, has no SETTINGS, or SETTINGS holds more than plain values
    def self.load(path)
      literals = Literals.new(path)
      settings = literals.constant(:SETTINGS)
      raise Error, "#{path} doesn't define SETTINGS" if settings.nil?
      raise Error, "#{path}: SETTINGS should be a hash" unless settings.is_a?(Hash)

      filler = literals.constant(:FILLER) || []
      raise Error, "#{path}: FILLER should be a list of words" unless filler.is_a?(Array) && filler.all?(String)

      Schema.new(settings.map { |key, options| setting(key.to_s, options) }, filler: (FILLER + filler).uniq)
    end

    def self.setting(key, options)
      raise Error, "#{key}: its options should be a hash" unless options.is_a?(Hash)

      options = options.transform_keys { _1.to_s.to_sym }
      check_key(key, options)
      common = common_options(key, options)
      return Setting.new(**common, quoted: true) unless options[:values]

      Setting.new(**common, values: values(key, options), qualifiers: options[:shades] == true,
                            many: options[:many] == true)
    end

    # A key needs a name for each level, and its options are among the known ones.
    def self.check_key(key, options)
      parts = key.split(".", -1)
      if parts.empty? || parts.any?(&:empty?)
        raise Error, %(#{key.inspect} can't be a key: it needs a name, like "theme_colour" or "dragon.tongue")
      end

      unknown = options.keys - OPTIONS
      raise Error, "#{key}: #{unknown.first} isn't an option (#{OPTIONS.join(", ")})" if unknown.any?
    end

    # Each word a request can use, with the value it stands for.
    def self.values(key, options)
      values = list(options[:values], key, "values").to_h { [NLtoYAML.normalize(_1), _1] }
      synonyms = options[:synonyms] || {}
      raise Error, "#{key}: synonyms should be a hash" unless synonyms.is_a?(Hash)

      synonyms.each do |word, value|
        meant = values[NLtoYAML.normalize(value)]
        raise Error, "#{key}: the synonym #{word} should stand for one of the values, not #{value}" unless meant

        values[NLtoYAML.normalize(word)] = meant
      end
      values
    end

    # The options every setting can have, checked.
    def self.common_options(key, options)
      never = options[:never]
      never = never.transform_values { Array(_1) } if never.is_a?(Hash)
      names = list(options[:names], key, "names")
      common = { key:, phrase: phrase(key, names), names:, say: options[:say], only: options[:only],
                 default: options[:default], never: }
      check(key, common)
      check_never(key, never)
      common
    end

    # The name used in messages: the one the key was made from, with its hyphens and other marks
    # ("e-mail format" for e_mail_format), else the key with spaces.
    def self.phrase(key, names)
      last = key.split(".").last
      names.find { _1 != last && NLtoYAML.keyword(_1) == last } || last.tr("_", " ")
    end

    def self.check(key, options)
      only, default = options.values_at(:only, :default)
      check_say(key, options[:say])
      unless only.nil? || (only.is_a?(Hash) && only.size == 1 && only.first.all?(String))
        raise Error, %(#{key}: only should name one choice, like only: {"animal" => "dragon"})
      end
      return if default.nil? || Array(default).all?(String)

      raise Error, "#{key}: default should be a value, or a list of values"
    end

    def self.check_say(key, say)
      format(say, "") unless say.nil?
    rescue ArgumentError, TypeError
      raise Error, %(#{key}: say should be a sentence with %s for the value, like "The size will be %s.")
    end

    def self.check_never(key, never)
      return if never.nil? || (never.is_a?(Hash) && never.all? { |k, v| k.is_a?(String) && Array(v).all?(String) })

      raise Error, %(#{key}: never should list the values it can't go with, like never: {"state" => ["leafless"]})
    end

    def self.list(words, key, what)
      return words if words.is_a?(Array) && words.any? && words.all?(String)

      raise Error, "#{key}: #{what} should be a list of words, like words(%w[red green])"
    end

    private_class_method :setting, :check_key, :values, :common_options, :phrase, :check, :check_say, :check_never,
                         :list

    # Turns the parsed file's plain values into Ruby values, without running anything.
    class Literals
      # Options that only count by being there, unless they're false or nil; their values aren't read.
      PRESENCE = %i[shades].freeze
      # nil, true and false.
      KEYWORDS = { Prism::NilNode => nil, Prism::TrueNode => true, Prism::FalseNode => false }.freeze

      def initialize(path)
        @path = path
        parsed = Prism.parse(NLtoYAML.read_file(path), filepath: path)
        if parsed.failure?
          error = parsed.errors.first
          raise Error, "#{path}:#{error.location.start_line}: #{error.message}"
        end

        @constants = parsed.value.statements.body.grep(Prism::ConstantWriteNode).to_h { [_1.name, _1.value] }
        @reading = []
      end

      # @return [Object, nil] the constant's value, or nil if the file doesn't set it
      def constant(name)
        node = @constants[name] or return
        raise Error, "#{@path}: #{name} refers to itself" if @reading.include?(name)

        @reading << name
        value(node)
      ensure
        @reading.delete(name)
      end

      private

      def value(node)
        case node
        when Prism::StringNode then node.unescaped
        when Prism::IntegerNode, Prism::FloatNode then node.slice
        when Prism::SymbolNode then node.unescaped.to_sym
        when *KEYWORDS.keys then KEYWORDS[node.class]
        when Prism::ArrayNode then node.elements.map { value(_1) }
        when Prism::HashNode, Prism::KeywordHashNode then hash_value(node)
        when Prism::ConstantReadNode then @constants.key?(node.name) ? constant(node.name) : not_plain(node)
        when Prism::CallNode then call(node)
        else not_plain(node)
        end
      end

      def hash_value(node)
        node.elements.each_with_object({}) do |pair, hash|
          not_plain(pair) unless pair.is_a?(Prism::AssocNode)
          key = value(pair.key)
          raise Error, "#{@path}:#{pair.location.start_line}: #{key} is there twice" if hash.key?(key)

          hash[key] = PRESENCE.include?(key) ? there?(pair.value) : value(pair.value)
        end
      end

      # false and nil turn such an option off. Anything else turns it on, read or not.
      def there?(node) = KEYWORDS.fetch(node.class, true) ? true : false

      def call(node)
        not_plain(node) if node.block
        args = node.arguments&.arguments || []
        return value(args.first) if node.receiver.nil? && node.name == :words && args.size == 1
        return value(node.receiver) if node.receiver && node.name == :freeze && args.empty?

        not_plain(node)
      end

      def not_plain(node)
        code = node.slice.lines.first.strip
        raise Error, "#{@path}:#{node.location.start_line}: only plain values can be read, not #{code}"
      end
    end
    private_constant :Literals
  end
end
