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

  def test_a_numbered_line_is_not_a_heading
    assert_equal ["#1 A green theme.", "#2 Use ERB."], NLtoYAML::Markdown.sentences("#1 A green theme.\n#2 Use ERB.\n")
    assert_equal ["Use ERB."], NLtoYAML::Markdown.sentences("#Wishes\n# 1. First\nUse ERB.\n")
  end

  def test_a_line_under_a_sentence_only_separates
    assert_equal ["A green theme.", "Use ERB."], NLtoYAML::Markdown.sentences("A green theme.\n---\nUse ERB.\n")
    assert_equal ['The title is "Leaf".', "Use ERB."],
                 NLtoYAML::Markdown.sentences(%(The title is "Leaf".\n===\nUse ERB.\n))
    assert_equal ["Use ERB."], NLtoYAML::Markdown.sentences("What I want\n---\nUse ERB.\n")
  end

  def test_any_line_break_ends_a_line
    assert_equal ["A green theme.", "Use ERB."], NLtoYAML::Markdown.sentences("A green theme.\rUse ERB.\r")
    assert_equal ["A green theme with ERB.", "Use Liquid."],
                 NLtoYAML::Markdown.sentences("A green theme\vwith ERB.\fUse Liquid.\u2028")
  end

  def test_marks_nobody_sees_do_not_split_a_word
    text = "A gre\u00ADen the\u200Bme, with\u2060 ERB\uFEFF. The title is \"Le\u00ADaf\"."
    assert_equal ["A green theme, with ERB.", 'The title is "Leaf".'], NLtoYAML::Markdown.sentences(text)
  end

  def test_a_line_that_ends_with_a_colon_goes_with_what_comes_next
    text = <<~MD
      - Theme:
        - green
      - Border:

        thin

      The title is:
      "Leaf"

      Colours:
      - red
      - blue
    MD
    assert_equal ["Theme: green", "Border: thin", 'The title is: "Leaf"', "Colours: red", "blue"],
                 NLtoYAML::Markdown.sentences(text)
  end
end
