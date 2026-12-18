require_relative "test_helper"

class MarkdownTest < Minitest::Test
  def test_abbreviations_do_not_end_a_sentence
    text = "The title is Dr. No and the theme is red. Use ERB, e.g. for speed. Use Liquid."
    assert_equal ["The title is Dr. No and the theme is red.", "Use ERB, e.g. for speed.", "Use Liquid."],
                 NLtoYAML::Markdown.sentences(text)
  end
end
