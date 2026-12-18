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
end
