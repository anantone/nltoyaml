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

  def test_any_kind_of_space_goes_between_the_words_of_a_definition
    schema = NLtoYAML::Definitions.new("- The theme\u00A0colour can\u00A0be green or dark\u2009red.\n").schema
    assert_equal "theme_colour", schema.settings.first.key
    assert_equal({ "green" => "green", "dark red" => "dark red" }, schema["theme_colour"].values)
  end

  def test_names_with_accents_have_their_plural
    schema = NLtoYAML::Definitions.new("- The café can be open or closed.\n").schema
    assert_equal 1, schema.mentions("Both cafés are open.").size
    assert_empty schema.mentions("The cafétéria is open.")
  end

  def test_a_colon_can_come_before_the_values
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The size can be: small, medium or large.
      - The format is one of: HTML, text.
    MD
    assert_equal [%w[small medium large], %w[HTML text]], schema.settings.map(&:choices)
  end

  def test_a_default_said_another_way_is_reported_not_read_as_a_value
    ["The size can be small or large (default: small).",
     "The size can be small or large, small by default."].each do |sentence|
      message = NLtoYAML::Definitions.new("- #{sentence}\n").problems.first.message
      assert_includes message, %(isn't read as a value. For a default, write "(by default)" right after its value)
    end
    schema = NLtoYAML::Definitions.new("- The theme can be default or dark.\n").schema
    assert_equal %w[default dark], schema["theme"].choices
  end

  def test_a_default_is_a_list_once_the_setting_takes_several_values
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The state can be bare (by default) or leafy.
      - The state can also be any of mossy.
    MD
    assert_equal ["bare"], schema["state"].default
  end

  def test_the_words_for_several_values
    ["can be several of", "can be some of", "can be many of", "can be one or several of", "can be any of:",
     "can be several:", "are several of", "are one or more of", "are any number of", "are also some of"].each do |words|
      sizes = NLtoYAML::Definitions.new("- The sizes #{words} 10, 20 or 30.\n").schema["sizes"]
      assert_equal [%w[10 20 30], true], [sizes.choices, sizes.many?], words
    end
  end

  def test_a_word_for_several_can_be_a_value_itself
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The count can be many or few.
      - The copies can be several, two or one.
    MD
    assert_equal [%w[many few], %w[several two one]], schema.settings.map(&:choices)
    assert schema.settings.none?(&:many?)
  end

  def test_a_value_keeps_the_colon_inside_it
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The ratio can be 16:9 (by default) or 4:3, and the start can be 9:00 or 10:30.
      - The homepage can be https://a.example or https://b.example.
      - A page can have several parts: header, body or footer.
    MD
    assert_equal [%w[16:9 4:3], %w[9:00 10:30], %w[https://a.example https://b.example], %w[header body footer]],
                 schema.settings.map(&:choices)
    assert_equal "16:9", schema["ratio"].default
  end
end
