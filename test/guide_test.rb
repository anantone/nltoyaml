require_relative "test_helper"

class GuideTest < Minitest::Test
  include CLIHelpers
  include ReaderHelpers

  def test_the_guide_lists_what_can_be_set
    guide = NLtoYAML::Guide.markdown(website)
    assert_includes guide, "## Theme colour\n\n- Choose from green, red, blue, orange, purple, yellow, black " \
                           "or white.\n"
    assert_includes guide, %(- Shades like "dark green" are fine: they're read as plain green.\n)
    assert_includes guide, "- Other words for it: colour, color or theme.\n"
    assert_includes guide, %(- "embedded ruby" also means ERB.\n)
    assert_includes guide, %(## Title\n\n- Any text, in quotes: The title is "My title".\n)
  end

  def test_the_example_reads_without_questions
    [website, newsletter, colours].each do |schema|
      guide = NLtoYAML::Guide.markdown(schema)
      example = guide[/For example:\n\n((?:    .*\n)+)/, 1].gsub(/^    /, "")
      request = NLtoYAML::Request.new(schema).read(example)
      assert_empty request.problems
      assert_equal schema.settings.map(&:key).sort, request.values.keys.sort
    end
  end

  def test_guide_command_prints_markdown
    status, out, = run_cli("guide", example("website/definitions.md"))
    assert_equal 0, status
    assert out.start_with?("# What you can ask for\n")
    assert_equal 1, run_cli("guide").first
  end

  def test_the_example_leaves_out_a_sentence_that_would_change_another
    settings = { "mode" => %w[depth light], "light" => %w[on off] }.map do |name, values|
      NLtoYAML::Setting.new(key: name, phrase: name, names: [name], values: values.to_h { [_1, _1] })
    end
    guide = NLtoYAML::Guide.markdown(NLtoYAML::Schema.new(settings))
    assert_includes guide, "    The mode is depth.\n"
    refute_includes guide, "The light is on."
  end

  def test_a_name_that_ends_in_s_is_not_always_a_plural
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The alias can be short or long.
      - The DNS can be internal or external.
    MD
    assert_includes NLtoYAML::Guide.markdown(schema), "    The alias is short.\n    The dns is internal.\n"
    refute schema["alias"].plural?
    assert_empty schema.mentions("Use the DN, with alia.")
  end
end
