module NLtoYAML
  module SettingsFile
    WORDS = /\A\(\?<!\[\\w-\]\)\(\?:(.*)\)\(\?!\[\\w-\]\)\z/m

    def self.load(path)
      mod = Module.new
      mod.module_eval("extend self\n#{File.read(path, encoding: "UTF-8")}", File.expand_path(path), 0)
      raise Error, "#{path} doesn't define SETTINGS" unless mod.const_defined?(:SETTINGS, false)

      filler = mod.const_defined?(:FILLER, false) ? (FILLER + mod::FILLER).uniq : FILLER
      Schema.new(mod::SETTINGS.map { |key, options| setting(key.to_s, options) }, filler:)
    rescue Error
      raise
    rescue ScriptError, StandardError => e
      raise Error, "can't read #{path}: #{e.message}"
    end

    def self.setting(key, options)
      names = words(options[:names], key, "names")
      phrase = key.tr("_", " ")
      return Setting.new(key:, phrase:, names:, quoted: true, say: options[:say]) unless options[:values]

      values = words(options[:values], key, "values").to_h { [NLtoYAML.normalize(_1), _1] }
      (options[:synonyms] || {}).each { |word, value| values[NLtoYAML.normalize(word)] = value.to_s }
      Setting.new(key:, phrase:, names:, values:, qualifiers: !options[:shades].nil?, say: options[:say])
    end

    def self.words(regex, key, what)
      inner = regex.is_a?(Regexp) && regex.source[WORDS, 1]
      raise Error, "#{key}: can't read its #{what}, they should be written with words([...])" unless inner

      inner.split(/(?<!\\)\|/).map { _1.gsub(/\\(.)/m, '\1') }
    end
  end
end
