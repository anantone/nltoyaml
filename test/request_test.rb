require_relative "test_helper"

class RequestTest < Minitest::Test
  include ReaderHelpers

  def test_a_later_value_asks_which_to_keep
    asker = ScriptedAsker.new(["red (earlier)"])
    request = NLtoYAML::Request.new(website, asker).read("- The theme is red.\n- The theme is blue.\n")
    assert_equal({ "theme_colour" => "red" }, request.config)
    assert_equal ["The theme colour was red earlier. Which one do you want?"], asker.asked.map(&:first)
    assert_equal({ "theme_colour" => "red" }, request.results.last.kept)
    assert_empty request.results.last.settings
  end

  def test_the_new_value_can_win
    asker = ScriptedAsker.new(["blue (new)"])
    request = NLtoYAML::Request.new(website, asker).read("- The theme is red.\n- The theme is blue.\n")
    assert_equal({ "theme_colour" => "blue" }, request.config)
    assert_equal ["theme_colour"], request.results.last.overrides
  end

  def test_without_questions_the_later_value_wins
    request = NLtoYAML::Request.new(website).read("- The theme is red.\n- The theme is blue.\n")
    assert_equal({ "theme_colour" => "blue" }, request.config)
    assert_empty request.problems
  end

  def test_the_same_value_twice_is_not_a_question
    asker = ScriptedAsker.new([])
    request = NLtoYAML::Request.new(website, asker).read("- The theme is light green.\n- The theme is green.\n")
    assert_empty asker.asked
    assert_equal({ "theme_colour" => "green" }, request.config)
    assert_empty request.notes
  end

  def test_numbers_and_true_or_false_keep_their_type_in_the_yaml
    request = NLtoYAML::Request.new(layout).read(<<~MD)
      The line height is 1.5 and the margin is -10. The cache is on. The sizes are 10 and 30.
      The width is 200. The python version is 3.10. The code is 007. Comments: yes. The year is "2026".
    MD
    assert_empty request.problems
    assert_equal <<~YAML, request.config.to_yaml
      ---
      columns: 2
      line_height: 1.5
      margin: -10
      cache: true
      debug_mode: false
      sizes:
      - 10
      - 30
      width: '200'
      python_version: '3.10'
      code: '007'
      comments: 'yes'
      year: '2026'
    YAML
    assert_equal({ "columns" => "2", "cache" => "true", "sizes" => %w[10 30] },
                 request.values.slice("columns", "cache", "sizes"))
  end

  def test_a_settings_file_gives_the_same_types
    Dir.mktmpdir do |dir|
      path = File.join(dir, "settings.rb")
      File.write(path, NLtoYAML::Writer.ruby(layout))
      request = NLtoYAML::Request.new(NLtoYAML.load(path)).read("The line height is 2. The cache is off. Size 20.")
      assert_equal({ "columns" => 2, "line_height" => 2, "cache" => false, "debug_mode" => false, "sizes" => [20] },
                   request.config)
    end
  end

  def test_a_value_that_is_not_one_of_the_numbers_stays_as_it_is
    columns = layout["columns"]
    assert_equal [3, "many", [1, "x"]], [columns.typed("3"), columns.typed("many"), columns.typed(%w[1 x])]
    assert_equal [true, "maybe"], [layout["cache"].typed("true"), layout["cache"].typed("maybe")]
    assert_equal "1.50", layout["line_height"].typed("1.50")
  end

  private

  def layout
    @layout ||= NLtoYAML::Definitions.new(<<~MD).schema
      - The columns can be 1, 2 (by default) or 3.
      - The line height can be 1.2, 1.5 or 2.
      - The margin can be -10, 0 or 10.
      - The cache can be true or false.
      - On means true, and off means false.
      - The debug mode can be True or False (by default).
      - The sizes can be several of 10, 20 or 30.
      - The width can be 100, 200 or auto.
      - The python version can be 3.9, 3.10 or 3.11.
      - The code can be 007 or 008.
      - The comments can be yes or no.
      - The year can be any text in quotes.
    MD
  end
end
