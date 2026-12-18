require_relative "test_helper"

class SettingsFileTest < Minitest::Test
  include ReaderHelpers

  def test_reads_the_original_settings_rb
    schema = NLtoYAML.load(File.join(FIXTURES, "settings.rb"))
    assert_equal %w[theme_color template_engine title], schema.settings.map(&:key)
    assert_equal %w[color colour theme], schema["theme_color"].names
    assert_equal %w[erb serbea liquid], schema["template_engine"].choices
    assert schema["theme_color"].qualifiers
    assert schema["title"].quoted?
    assert_equal "The site theme will be green.", schema["theme_color"].describe("green")
    assert_reads schema, "I want a website that uses ERB for templating, the theme should be light green " \
                         'and the title is "Not on my watch".',
                 { "theme_color" => "green", "template_engine" => "erb", "title" => "Not on my watch" },
                 asked: [], notes: { "theme_color" => "light green" }
  end

  def test_reads_a_file_made_by_set_settings
    schema = NLtoYAML.load(File.join(FIXTURES, "generated_settings.rb"))
    assert_equal ["theme colour", "colour", "color", "theme"], schema["theme_colour"].names
    assert_equal "The template engine will be erb.", schema["template_engine"].describe("erb")
  end

  def test_files_written_by_define_read_back_the_same
    Dir.mktmpdir do |dir|
      path = File.join(dir, "settings.rb")
      File.write(path, NLtoYAML::Writer.ruby(website))
      again = NLtoYAML.load(path)
      website.settings.zip(again.settings).each do |a, b|
        assert_equal [a.key, a.names, a.values, a.quoted?, a.qualifiers, a.say_template],
                     [b.key, b.names, b.values, b.quoted?, b.qualifiers, b.say_template]
      end
    end
  end

  def test_names_from_definitions_are_never_run_as_code
    Dir.mktmpdir do |dir|
      marker = File.join(dir, "ran")
      schema = NLtoYAML::Definitions.new(<<~MD).schema
        - The theme colour can be green or red.
        - The theme colour is also called x];`touch #{marker}`;%w[y or a(b.
        - Shades like light green are read as the plain theme colour.
      MD
      path = File.join(dir, "settings.rb")
      File.write(path, NLtoYAML::Writer.ruby(schema))
      again = NLtoYAML.load(path)
      refute File.exist?(marker), "loading a written settings file ran a name as code"
      assert_equal schema["theme_colour"].names, again["theme_colour"].names
      assert_includes again.filler, "x];`touch"
    end
  end

  def test_bad_files_are_reported
    Dir.mktmpdir do |dir|
      {
        "none.rb" => "X = 1\n",
        "broken.rb" => "SETTINGS = {\n",
        "odd.rb" => %(SETTINGS = { "a" => { names: /a/, values: /b/ } }\n)
      }.each do |name, code|
        File.write(File.join(dir, name), code)
        assert_raises(NLtoYAML::Error, name) { NLtoYAML.load(File.join(dir, name)) }
      end
    end
  end
end
