$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
require "nltoyaml"
require "nltoyaml/cli"
require "minitest/autorun"
require "stringio"
require "tmpdir"

EXAMPLES = File.expand_path("../examples", __dir__)
FIXTURES = File.expand_path("fixtures", __dir__)

class ScriptedAsker
  attr_reader :asked

  def initialize(answers)
    @answers = answers
    @asked = []
  end

  def choose(_sentence, prompt, options)
    @asked << [prompt, options]
    answer = @answers.shift
    answer.is_a?(Integer) ? answer - 1 : options.index(answer)
  end

  def text(_sentence, prompt)
    @asked << [prompt, nil]
    @answers.shift
  end
end

module ReaderHelpers
  def website = @website ||= NLtoYAML.load(File.join(EXAMPLES, "website/definitions.md"))

  def newsletter = @newsletter ||= NLtoYAML.load(File.join(EXAMPLES, "newsletter/definitions.md"))

  def colours
    @colours ||= NLtoYAML::Definitions.new(<<~MD).schema
      - The background colour can be white, black or grey.
      - The text colour can be white, black or navy.
      - The title can be any text in quotes.
    MD
  end

  def read(schema, sentence, *answers)
    asker = ScriptedAsker.new(answers)
    [NLtoYAML::Reader.new(schema, asker).read(sentence), asker.asked.map(&:first)]
  end

  def assert_reads(schema, sentence, values, *answers, asked: nil, notes: {})
    result, prompts = read(schema, sentence, *answers)
    assert result.ok?, "#{sentence}: #{result.problems.inspect}"
    assert_equal values, result.settings
    assert_equal notes, result.notes
    assert_equal asked, prompts if asked
    result
  end
end
