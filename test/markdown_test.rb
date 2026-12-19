require_relative "test_helper"

class MarkdownTest < Minitest::Test
  def test_abbreviations_do_not_end_a_sentence
    text = "The title is Dr. No and the theme is red. Use ERB, e.g. for speed. Use green, red, etc. for now. " \
           "Use Liquid."
    assert_equal ["The title is Dr. No and the theme is red.", "Use ERB, e.g. for speed.",
                  "Use green, red, etc. for now.", "Use Liquid."], NLtoYAML::Markdown.sentences(text)
  end

  def test_headings_comments_code_and_rules_are_skipped
    text = <<~MD
      ---
      title: front matter
      author: someone
      ---

      Website settings
      ================

      # A heading
         ## An indented one

      Use ERB.
      Then, on the next line, a green theme.

      <!-- Use Liquid.
           Still the comment. -->

      ```
      Use Serbea.
      ```
      - A list item
        on two lines.
      ---
      * * *
      -
    MD
    assert_equal ["Use ERB.", "Then, on the next line, a green theme.", "A list item on two lines."],
                 NLtoYAML::Markdown.sentences(text)
  end

  def test_marks_are_left_out_but_not_what_is_in_quotes
    text = <<~MD
      > A **green** theme, with `ERB`
      > and _italics_, please.

      1. The title is "Hello *World*", see [this one](https://example.com/red).
      * A ~~red~~ blue snake_case, and 2 * 3.
      Bell\a and escape\e[31m are dropped.
    MD
    assert_equal ["A green theme, with ERB and italics, please.", 'The title is "Hello *World*", see this one.',
                  "A blue snake_case, and 2 * 3.", "Bell and escape[31m are dropped."],
                 NLtoYAML::Markdown.sentences(text)
  end
end
