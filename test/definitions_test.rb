require_relative "test_helper"

class DefinitionsTest < Minitest::Test
  def test_website_definitions
    schema = NLtoYAML.load(File.join(EXAMPLES, "website/definitions.md"))
    assert_equal %w[theme_colour template_engine title], schema.settings.map(&:key)

    theme = schema["theme_colour"]
    assert_equal ["theme colour", "colour", "color", "theme"], theme.names
    assert_equal %w[green red blue orange purple yellow black white], theme.choices
    assert theme.qualifiers

    engine = schema["template_engine"]
    assert_equal %w[ERB Serbea Liquid], engine.choices
    assert_equal "ERB", engine.values["embedded ruby"]

    title = schema["title"]
    assert title.quoted?
    assert_equal %w[title called named name], title.names
  end

  def test_values_can_have_several_words_and_other_words
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The layout can be one column, two columns or "grid".
      - Single means one column.
      - The footer can be anything.
    MD
    assert_equal ["one column", "two columns", "grid"], schema["layout"].choices
    assert_equal "one column", schema["layout"].values["single"]
    assert schema["footer"].quoted?
  end

  def test_two_definitions_in_one_sentence
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The size can be small, medium or large; the shape can be round or square.
      - Tiny means small, and huge means large.
      - The accent can be green, red or blue, in any shade.
    MD
    assert_equal %w[small medium large], schema["size"].choices
    assert_equal %w[round square], schema["shape"].choices
    assert_equal "small", schema["size"].values["tiny"]
    assert_equal "large", schema["size"].values["huge"]
    assert_equal %w[green red blue], schema["accent"].choices
    assert schema["accent"].qualifiers
  end

  def test_shared_head_words_are_not_added_as_names
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The background colour can be white or black.
      - The text colour can be white or black.
    MD
    assert_equal ["background colour"], schema["background_colour"].names
    assert_equal [["white", schema["background_colour"], schema["text_colour"]],
                  ["black", schema["background_colour"], schema["text_colour"]]], schema.shared_values
  end

  def test_problems_are_reported_per_sentence
    definitions = NLtoYAML::Definitions.new(<<~MD)
      - Blah blah.
      - Teal means blue.
      - The colour is also called hue.
      - Shades are fine.
      - The title can be any text in quotes.
      - The title can also be red.
      - The size can be small or large.
      - Big means small.
      - Big means large.
    MD
    assert_equal([
                   ["Blah blah.", %(not understood, try something like "The colour can be green or red.")],
                   ["Teal means blue.", %(don't know what "blue" is)],
                   ["The colour is also called hue.", %(don't know which setting "colour" is)],
                   ["Shades are fine.", "say which setting the shades are for"],
                   ["The title can also be red.", "title takes any text in quotes"],
                   ["Big means large.", %("Big" already means small)]
                 ], definitions.problems.map { [_1.sentence, _1.message] })
    assert_raises(NLtoYAML::Error) { NLtoYAML::Definitions.new("Hello.").schema }
  end

  def test_a_value_of_two_settings_cannot_have_its_own_settings_unless_named
    definitions = NLtoYAML::Definitions.new(<<~MD)
      - The background can be white or black.
      - The text can be white or black.
      - White can have a thin edge or a thick edge.
    MD
    assert_equal [%("white" is a value of background and text: say which)], definitions.problems.map(&:message)
  end

  def test_loading_a_file_with_problems_lists_them
    Dir.mktmpdir do |dir|
      path = File.join(dir, "definitions.md")
      File.write(path, "- Blah blah.\n- The size can be big.\n- Teal means blue.\n")
      error = assert_raises(NLtoYAML::Error) { NLtoYAML.load(path) }
      assert_equal <<~TEXT.chomp, error.message
        Blah blah. (not understood, try something like "The colour can be green or red.")
        Teal means blue. (don't know what "blue" is)
      TEXT
    end
  end
end
