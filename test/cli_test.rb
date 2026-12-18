require_relative "test_helper"

class CLITest < Minitest::Test
  def run_cli(*args, input: "")
    out = StringIO.new
    err = StringIO.new
    status = NLtoYAML::CLI.new(input: StringIO.new(input), out:, err:).run(args)
    [status, out.string, err.string]
  end

  def example(path) = File.join(EXAMPLES, path)

  def test_asks_then_saves
    Dir.mktmpdir do |dir|
      saved = File.join(dir, "config.yml")
      status, out, = run_cli(example("newsletter/definitions.md"), example("newsletter/request.md"), "-o", saved,
                             input: "1\nsubject prefix\ny\n")
      assert_equal 0, status
      assert_includes out, "Which sender name did you mean?"
      assert_includes out, %(you wrote "deep orange", read as plain orange)
      assert_equal "[LPJ]", YAML.safe_load_file(saved)["subject_prefix"]
      assert_equal "Friday", YAML.safe_load_file(saved)["send_day"]
    end
  end

  def test_answers_are_saved_and_replayed
    Dir.mktmpdir do |dir|
      saved = File.join(dir, "config.yml")
      answers = File.join(dir, "answers.yml")
      args = [example("newsletter/definitions.md"), example("newsletter/request.md"), "-o", saved, "--answers", answers]
      assert_equal 0, run_cli(*args, input: "1\nsubject prefix\ny\n").first
      first = File.read(saved)
      assert_includes File.read(answers), "Which sender name did you mean?"

      File.delete(saved)
      assert_equal 0, run_cli(*args, "-n", "-y").first
      assert_equal first, File.read(saved)

      status, out, = run_cli(*args, input: "y\n")
      assert_equal 0, status
      assert_includes out, %(> "Le Petit Journal" (saved answer))
    end
  end

  def test_no_questions_saves_nothing
    Dir.mktmpdir do |dir|
      saved = File.join(dir, "config.yml")
      status, out, err = run_cli("-n", example("newsletter/definitions.md"), example("newsletter/request.md"), "-o",
                                 saved)
      assert_equal 1, status
      assert_includes out, "needs an answer: Which sender name did you mean?"
      assert_includes err, "1 sentence(s) still need an answer. Nothing saved."
      refute File.exist?(saved)
    end
  end

  def test_yaml_to_the_screen_from_a_ready_settings_file
    status, out, err = run_cli(File.join(FIXTURES, "settings.rb"), example("website/request.md"), "-o", "-", "-y")
    assert_equal 0, status
    assert_equal({ "theme_color" => "green", "template_engine" => "erb", "title" => "Not on my watch" },
                 YAML.safe_load(out))
    assert_includes err, "The site theme will be green."
  end

  def test_cancel_saves_nothing
    Dir.mktmpdir do |dir|
      saved = File.join(dir, "config.yml")
      status, _, err = run_cli(example("website/definitions.md"), example("website/request.md"), "-o", saved,
                               input: "n\n")
      assert_equal 1, status
      assert_includes err, "Cancelled."
      refute File.exist?(saved)
    end
  end

  def test_check_and_define
    status, out, = run_cli("check", example("website/definitions.md"))
    assert_equal 0, status
    assert_includes out, "template_engine: ERB (or embedded ruby), Serbea, Liquid"

    Dir.mktmpdir do |dir|
      path = File.join(dir, "website.rb")
      assert_equal 0, run_cli("define", example("website/definitions.md"), path).first
      assert_equal "ERB", NLtoYAML.load(path)["template_engine"].values["embedded ruby"]
      status, _, err = run_cli("define", example("website/definitions.md"), path, input: "n\n")
      assert_equal 1, status
      assert_includes err, "Cancelled."
    end
  end

  def test_bad_definitions_and_missing_files
    Dir.mktmpdir do |dir|
      defs = File.join(dir, "defs.md")
      File.write(defs, "- Blah blah.\n")
      status, out, err = run_cli(defs, example("website/request.md"))
      assert_equal 1, status
      assert_includes out, "?? Blah blah."
      assert_includes err, "1 definition(s) not understood."
    end
    status, _, err = run_cli("nowhere.md", example("website/request.md"))
    assert_equal 1, status
    assert_includes err, "No such file: nowhere.md"
  end
end
