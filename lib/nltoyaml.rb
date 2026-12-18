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
  FILLER = %w[a an the is are be was it its this that and or also of to in on for with as by use using
              like love want need prefer pick choose make set go do try keep change switch just plain pure
              please].map(&:freeze).freeze
  ARTICLES = %w[a an the].freeze
  QUOTED = /"([^"]*)"|“([^”]*)”/
  NEGATION = /(?<![\w'])(?:not|no|none|nor|neither|never|cannot|without|except|avoid|instead\s+of|
              (?:rather|other)\s+than|\w+n['’]t)(?![\w'])/ix
  # The choice that lets someone type a text value.
  TYPE_IT = "type it".freeze
  private_constant :ARTICLES, :QUOTED, :NEGATION, :TYPE_IT

  # @private
  def self.normalize(text) = text.to_s.downcase.split.join(" ")

  # @private
  def self.alternatives(words) = words.map { |w| w.split.map { Regexp.escape(_1) }.join('\s+') }.join("|")

  # @private
  # The name with its last word in the singular: "powers" gives "power", "zebras" gives "zebra".
  def self.singular(name)
    name.sub(/(\w+)\z/) do |word|
      case word
      when /[^aeiou]ies\z/i then word.sub(/ies\z/i, "y")
      when /(?:ch|sh|x|ss|zz)es\z/i then word.sub(/es\z/i, "")
      when /[^su]s\z/i then word.chop
      else word
      end
    end
  end

  # @private
  # The name with its last word in the plural: "power" gives "powers", "day" gives "days".
  def self.plural(name)
    name.sub(/(\w+)\z/) do |word|
      case word
      when /[^aeiou]y\z/i then word.sub(/y\z/i, "ies")
      when /(?:ch|sh|x|ss|zz)\z/i then "#{word}es"
      when /s\z/i then word
      else "#{word}s"
      end
    end
  end

  # @private
  # "a, b or c": the words joined for a sentence, with the given last joiner.
  def self.listing(words, last = "or")
    words.size < 2 ? words.join : "#{words[0..-2].join(", ")} #{last} #{words.last}"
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
require_relative "nltoyaml/reader"
require_relative "nltoyaml/request"
require_relative "nltoyaml/batch"
