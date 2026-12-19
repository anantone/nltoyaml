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
      assert_equal schema["theme_colour"].names, again["theme_colour"].names
      assert system(RbConfig.ruby, path), "the written settings file isn't valid Ruby"
      refute File.exist?(marker), "a name in a written settings file ran as code"
    end
  end

  def test_only_extra_filler_words_are_written
    refute_includes NLtoYAML::Writer.ruby(website), "FILLER"
    Dir.mktmpdir do |dir|
      path = File.join(dir, "settings.rb")
      File.write(path, <<~RUBY)
        FILLER = ["um", "x]y"]
        SETTINGS = { "size" => { names: words(%w[size]), values: words(%w[small large]), shades: true } }
      RUBY
      written = NLtoYAML::Writer.ruby(NLtoYAML.load(path))
      assert_includes written, %(FILLER = ["um", "x]y"]\n)
      assert_includes written, "shades: true,"
      File.write(path, written)
      again = NLtoYAML.load(path)
      assert_includes again.filler, "x]y"
      assert again["size"].qualifiers
      assert system(RbConfig.ruby, path), "the written settings file isn't valid Ruby"
    end
  end

  def test_writing_a_settings_file_leaves_filler_alone
    before = NLtoYAML::FILLER.map(&:dup)
    NLtoYAML::Writer.ruby(website)
    assert_equal before, NLtoYAML::FILLER
  end

  def test_settings_files_are_read_never_run
    Dir.mktmpdir do |dir|
      marker = File.join(dir, "ran")
      path = File.join(dir, "settings.rb")
      File.write(path, <<~RUBY)
        File.write(#{marker.inspect}, "top level")
        def words(list) = File.write(#{marker.inspect}, "words")
        `touch #{marker}`
        COLOURS = %w[red green].freeze
        SETTINGS = {
          "colour" => { names: words(%w[colour]), values: words(COLOURS), shades: system("touch #{marker}") },
          title: { names: words(["title", "name"]), say: "Called %s." }
        }
        at_exit { File.write(#{marker.inspect}, "exit") }
      RUBY
      schema = NLtoYAML.load(path)
      refute File.exist?(marker), "loading a settings file ran code from it"
      assert_equal %w[red green], schema["colour"].choices
      assert schema["colour"].qualifiers
      assert_equal %w[title name], schema["title"].names
    end
  end

  def test_code_in_values_is_refused_not_run
    Dir.mktmpdir do |dir|
      marker = File.join(dir, "ran")
      [
        %(words(`touch #{marker}`.split)),
        %(words(%w[a b].map { File.write(#{marker.inspect}, "") })),
        %(words(["a", "\#{File.write(#{marker.inspect}, "")}"])),
        %(words(LIST)),
        %(words(SELF))
      ].each do |values|
        path = File.join(dir, "settings.rb")
        loop = values.include?("SELF") ? "SELF = SELF\n" : ""
        settings = %(SETTINGS = { "a" => { names: words(%w[a]), values: #{values} } }\n)
        File.write(path, "def words(list) = list\n#{loop}#{settings}")
        error = assert_raises(NLtoYAML::Error, values) { NLtoYAML.load(path) }
        assert_match(/settings\.rb/, error.message)
      end
      refute File.exist?(marker)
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

  def test_options_of_the_wrong_kind_are_reported
    Dir.mktmpdir do |dir|
      path = File.join(dir, "settings.rb")
      size = "names: words(%w[size]), values: words(%w[big small])"
      {
        %("size" => "big") => "size: its options should be a hash",
        %("size" => { values: words(%w[big]) }) => "size: names should be a list of words",
        %("size" => { #{size}, synonyms: %w[large] }) => "size: synonyms should be a hash",
        %("size" => { #{size}, say: "100% sure: %s" }) => "size: say should be a sentence with %s for the value",
        %("size" => { #{size}, say: %w[big] }) => "size: say should be a sentence with %s for the value",
        %("size" => { #{size}, only: "big" }) => "size: only should name one choice",
        %("size" => { #{size}, default: { "a" => "b" } }) => "size: default should be a value, or a list of values",
        %("size" => { #{size}, never: "big" }) => "size: never should list the values it can't go with"
      }.each do |setting, message|
        File.write(path, "SETTINGS = { #{setting} }\n")
        error = assert_raises(NLtoYAML::Error, setting) { NLtoYAML.load(path) }
        assert_includes error.message, message
      end
    end
  end

  def test_files_that_are_missing_or_not_text_are_reported
    assert_equal "No such file: nowhere.rb", assert_raises(NLtoYAML::Error) { NLtoYAML.load("nowhere.rb") }.message
    assert_equal "No such file: nowhere.md", assert_raises(NLtoYAML::Error) { NLtoYAML.load("nowhere.md") }.message
    Dir.mktmpdir do |dir|
      path = File.join(dir, "latin1.md")
      File.binwrite(path, "- The th\xE8me can be green or red.\n")
      error = assert_raises(NLtoYAML::Error) { NLtoYAML.load(path) }
      assert_equal "#{path} isn't UTF-8 text: save it as UTF-8", error.message
      error = assert_raises(NLtoYAML::Error) { NLtoYAML.load(dir) }
      assert_equal "#{dir} can't be read: is a directory", error.message
    end
  end
end
