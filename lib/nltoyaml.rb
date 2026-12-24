require "yaml"

# Turns settings written in plain English into YAML.
#
# @example
#   schema = NLtoYAML.load("definitions.md")
#   request = NLtoYAML::Request.new(schema).read(File.read("request.md"))
#   request.config.to_yaml
module NLtoYAML
  # Raised when a file can't be read or understood.
  class Error < StandardError; end

  # Words skipped when looking for a value. A settings file can add its own with a FILLER constant.
  # A value that's one of them, like "on", is only read where something marks it as a value: the
  # sentence names its setting, gives another of its values or has nothing else, or the word
  # stands out by its capitals.
  FILLER = %w[a an the is are be was it its this that and or also of to in on for with as by use using
              like love want need prefer pick choose make set go do try keep change switch just plain pure
              please i we you me us my our your but so if then than at from into some any all very really
              quite too am were been have has had can could will would shall should may might must]
           .map(&:freeze).freeze
  ARTICLES = %w[a an the].freeze
  QUOTED = /"([^"]*)"|“([^”]*)”/
  # Abbreviations whose period doesn't end a sentence.
  ABBREVIATION = /\b(?:Dr|Mrs?|Ms|St|Prof|Jr|Sr|vs|etc|e\.g|i\.e)\./i
  # Not inside a longer or a hyphenated word: "no" isn't a negation in "Noël" or "no-reply".
  NEGATION = /(?<![[:word:]'’-])(?:not|no|none|nor|neither|never|cannot|without|except|avoid|instead\s+of|
              (?:rather|other)\s+than|(?:any|every)thing\s+but|[[:alpha:]]+n['’]t)(?![[:word:]'’-])/ix
  # The choice that lets someone type a text value.
  TYPE_IT = "type it".freeze
  # Singulars that the rules of singular would get wrong: "leave" for leaves, "new" for news,
  # "alia" for an alias.
  SINGULARS = { "leaves" => "leaf", "lives" => "life", "knives" => "knife", "wives" => "wife", "wolves" => "wolf",
                "shelves" => "shelf", "halves" => "half",
                **%w[news means goods odds customs series species alias analysis basis bias canvas chaos dns gas
                     https ios lens tls].to_h { [_1, _1] } }.freeze
  private_constant :ARTICLES, :QUOTED, :ABBREVIATION, :NEGATION, :TYPE_IT, :SINGULARS

  # @private
  # The text in lower case, with one plain space where there's any kind of space.
  def self.normalize(text) = text.to_s.downcase.gsub(/[[:space:]]+/, " ").strip

  # @private
  # The text as it's compared whatever its case: "Straße" and "STRASSE" give the same.
  def self.fold(text) = text.to_s.downcase(:fold).gsub(/[[:space:]]+/, " ").strip

  # @private
  # The source of a pattern for any of these words or phrases.
  def self.alternatives(words)
    words.map { |w| normalize(w).split.map { Regexp.escape(_1) }.join("[[:space:]]+") }.join("|")
  end

  # @private
  # The source of a pattern that isn't found inside a longer or a hyphenated word, in any
  # alphabet: "on" isn't in "garçon", nor "rich" in "Zürich". A number isn't found inside a
  # longer one either: the 5 of 1.5 and the 9 of 16:9 aren't numbers of their own.
  def self.whole(source)
    "(?<![[:word:]-])(?:(?!\\d)|(?<!\\d[.:]))(?:#{source})(?![[:word:]-])(?:(?<!\\d)|(?![.:]\\d))"
  end

  # @private
  # A text file's content. It should be UTF-8, unless it starts with a byte order mark that says otherwise.
  def self.read_file(path)
    raise Error, "No such file: #{path}" unless path && File.exist?(path)

    text = File.read(path, mode: "rb:BOM|UTF-8").encode("UTF-8")
    raise EncodingError unless text.valid_encoding?

    text
  rescue EncodingError
    raise Error, "#{path} isn't UTF-8 text: save it as UTF-8"
  rescue SystemCallError => e
    raise Error, "#{path} can't be read: #{e.class.new.message.downcase}"
  end

  # @private
  # The name with its last word in the singular: "powers" gives "power", "zebras" gives "zebra".
  def self.singular(name)
    name.sub(/([[:word:]]+)\z/) do |word|
      SINGULARS.fetch(word) do
        case word
        when /[^aeiou]ies\z/i then word.sub(/ies\z/i, "y")
        when /(?:ch|sh|x|ss|zz)es\z/i then word.sub(/es\z/i, "")
        when /[^su]s\z/i then word.chop
        else word
        end
      end
    end
  end

  # @private
  # The name with its last word in the plural: "power" gives "powers", "day" gives "days".
  def self.plural(name)
    name.sub(/([[:word:]]+)\z/) do |word|
      case word
      when *SINGULARS.values then SINGULARS.key(word)
      when /[^aeiou]y\z/i then word.sub(/y\z/i, "ies")
      when /(?:ch|sh|x|ss|zz)\z/i then "#{word}es"
      when /s\z/i then word
      else "#{word}s"
      end
    end
  end

  # @private
  # How many letters to add, drop or change to turn one word into the other.
  def self.distance(a, b)
    row = (0..b.size).to_a
    a.each_char.with_index(1) do |ca, i|
      prev = row[0]
      row[0] = i
      b.each_char.with_index(1) do |cb, j|
        prev, row[j] = row[j], [row[j] + 1, row[j - 1] + 1, prev + (ca == cb ? 0 : 1)].min
      end
    end
    row[b.size]
  end

  # @private
  # "a, b or c": the words joined for a sentence, with the given last joiner.
  def self.listing(words, last = "or")
    words.size < 2 ? words.join : "#{words[0..-2].join(", ")} #{last} #{words.last}"
  end

  # @private
  # The text as it goes in a YAML key: "e-mail format" gives "e_mail_format".
  def self.keyword(text) = text.gsub(/[^\p{Word}]+/, "_")

  # @private
  # What each choice of a question is picked by: numbers, or letters when a choice starts with a
  # number, so that a number typed never stands for a place in the list.
  def self.marks(choices)
    first = choices.any? { _1.match?(/\A"?-?\d/) } ? "a" : "1"
    (first..).first(choices.size)
  end

  # Loads plain-English definitions (.md) or a ready settings file (.rb).
  #
  # @param path [String]
  # @return [Schema]
  # @raise [Error] if the file can't be read or a definition isn't understood
  def self.load(path) = File.extname(path) == ".rb" ? SettingsFile.load(path) : Definitions.load(path)
end

require_relative "nltoyaml/version"
require_relative "nltoyaml/markdown"
require_relative "nltoyaml/setting"
require_relative "nltoyaml/schema"
require_relative "nltoyaml/definitions"
require_relative "nltoyaml/settings_file"
require_relative "nltoyaml/writer"
require_relative "nltoyaml/guide"
require_relative "nltoyaml/answers"
require_relative "nltoyaml/askers"
require_relative "nltoyaml/sentence"
require_relative "nltoyaml/reader"
require_relative "nltoyaml/request"
require_relative "nltoyaml/batch"
