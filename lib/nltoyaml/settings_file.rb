require "prism"

module NLtoYAML
  # Reads a ready settings file (.rb), like the ones `nltoyaml define` writes.
  #
  # The file is parsed, never run. Only SETTINGS and FILLER are read, and they may hold only plain
  # values: strings, lists, hashes, words([...]) and constants holding those. Anything else in the
  # file, like methods or a script part, is ignored.
  module SettingsFile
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

      common = common_options(key, options)
      return Setting.new(**common, quoted: true) unless options[:values]

      values = list(options[:values], key, "values").to_h { [NLtoYAML.normalize(_1), _1] }
      synonyms = options[:synonyms] || {}
      raise Error, "#{key}: synonyms should be a hash" unless synonyms.is_a?(Hash)

      synonyms.each { |word, value| values[NLtoYAML.normalize(word.to_s)] = value.to_s }
      Setting.new(**common, values:, qualifiers: options.key?(:shades), many: options[:many] == true)
    end

    # The options every setting can have, checked.
    def self.common_options(key, options)
      never = options[:never]
      never = never.transform_values { Array(_1) } if never.is_a?(Hash)
      common = { key:, phrase: key.split(".").last.tr("_", " "), names: list(options[:names], key, "names"),
                 say: options[:say], only: options[:only], default: options[:default], never: }
      check(key, common)
      check_never(key, never)
      common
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

    private_class_method :setting, :common_options, :check, :check_say, :check_never, :list

    # Turns the parsed file's plain values into Ruby values, without running anything.
    class Literals
      # Option values that only count by being there; they aren't read.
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
        node.elements.to_h do |pair|
          not_plain(pair) unless pair.is_a?(Prism::AssocNode)
          key = value(pair.key)
          [key, PRESENCE.include?(key) || value(pair.value)]
        end
      end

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
