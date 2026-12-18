require "yaml"

module NLtoYAML
  class Error < StandardError; end

  FILLER = %w[a an the is are be was it its this that and or also of to in on for with as by use using
              like love want need prefer pick choose make set go do try keep change switch just plain pure
              please].freeze
  ARTICLES = %w[a an the].freeze
  QUOTED = /"([^"]*)"|“([^”]*)”/
  NEGATION = /(?<![\w'])(?:not|no|none|nor|neither|never|cannot|without|except|avoid|instead\s+of|
              (?:rather|other)\s+than|\w+n['’]t)(?![\w'])/ix

  def self.normalize(text) = text.to_s.downcase.split.join(" ")

  def self.alternatives(words) = words.map { |w| w.split.map { Regexp.escape(_1) }.join('\s+') }.join("|")

  def self.load(path) = File.extname(path) == ".rb" ? SettingsFile.load(path) : Definitions.load(path)
end

require_relative "nltoyaml/version"
require_relative "nltoyaml/markdown"
require_relative "nltoyaml/setting"
require_relative "nltoyaml/schema"
require_relative "nltoyaml/definitions"
require_relative "nltoyaml/settings_file"
require_relative "nltoyaml/writer"
require_relative "nltoyaml/answers"
require_relative "nltoyaml/askers"
require_relative "nltoyaml/reader"
require_relative "nltoyaml/request"
