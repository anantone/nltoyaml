require_relative "test_helper"

class CLITest < Minitest::Test
  include CLIHelpers

  def test_asks_then_saves
    Dir.mktmpdir do |dir|
      saved = File.join(dir, "config.yml")
      status, out, = run_cli(example("newsletter/definitions.md"), unclear_request(dir), "-o", saved,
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
      args = [example("newsletter/definitions.md"), unclear_request(dir), "-o", saved, "--answers", answers]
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
      status, out, err = run_cli("-n", example("newsletter/definitions.md"), unclear_request(dir), "-o", saved)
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

  def test_numbers_and_true_or_false_are_saved_as_such
    Dir.mktmpdir do |dir|
      definitions = File.join(dir, "definitions.md")
      request = File.join(dir, "request.md")
      File.write(definitions, <<~MD)
        - The columns can be 1, 2 or 3.
        - The cache can be true or false.
        - The year can be any text in quotes.
      MD
      File.write(request, %(I want 2 columns. The cache is true. The year is "2026".\n))
      status, out, = run_cli(definitions, request, "-y", "-o", "-")
      assert_equal 0, status
      assert_equal "---\ncolumns: 2\ncache: true\nyear: '2026'\n", out
    end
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

  def test_help_and_version
    assert_equal [0, "#{NLtoYAML::VERSION}\n"], run_cli("-v").first(2)
    assert_includes run_cli("--help")[1], "--no-questions"
    %w[check define guide].each do |command|
      status, out, = run_cli(command, "-h")
      assert_equal 0, status
      assert_includes out, "nltoyaml guide DEFINITIONS"
      status, _, err = run_cli(command)
      assert_equal 1, status
      assert_includes err, "Usage:"
    end
    assert_includes run_cli[2], "Usage:"
    assert_includes run_cli(example("website/definitions.md"), example("website/request.md"), "--nope")[2],
                    "invalid option: --nope"
  end

  def test_a_file_to_read_is_never_written_over
    Dir.mktmpdir do |dir|
      request = File.join(dir, "request.md")
      FileUtils.cp(example("website/request.md"), request)
      twice = File.join(dir, "twice.yml")
      [["-o", request], ["-a", request], ["-o", twice, "-a", twice]].each do |options|
        status, _, err = run_cli(example("website/definitions.md"), request, "-n", "-y", *options)
        assert_equal 1, status
        assert_includes err, "would be overwritten: it's named twice in this command."
      end
      assert_equal File.read(example("website/request.md")), File.read(request)
      refute File.exist?(twice)

      link = File.join(dir, "link.yml")
      File.symlink(request, link)
      assert_equal 1, run_cli(example("website/definitions.md"), request, "-n", "-y", "-o", link).first
      assert_equal File.read(example("website/request.md")), File.read(request)
    end
  end

  def test_define_never_writes_over_the_file_it_reads
    Dir.mktmpdir do |dir|
      settings = File.join(dir, "settings.rb")
      assert_equal 0, run_cli("define", example("website/definitions.md"), settings).first
      written = "# Mine.\n#{File.read(settings)}"
      File.write(settings, written)
      status, _, err = run_cli("define", settings, File.join(dir, ".", "settings.rb"), "-y")
      assert_equal 1, status
      assert_includes err, "would be overwritten: it's named twice in this command."
      assert_equal written, File.read(settings)
    end
  end

  def test_files_from_other_editors
    Dir.mktmpdir do |dir|
      definitions = File.join(dir, "definitions.md")
      File.binwrite(definitions, "\xEF\xBB\xBF#{File.binread(example("website/definitions.md")).gsub("\n", "\r\n")}")
      request = File.join(dir, "request.md")
      File.binwrite(request, "\uFEFF#{File.read(example("website/request.md"))}".encode("UTF-16LE"))
      status, out, err = run_cli(definitions, request, "-n", "-y", "-o", "-")
      assert_equal [0, "---\ntheme_colour: green\ntemplate_engine: ERB\ntitle: Not on my watch\n"], [status, out]
      assert_includes err, "ok I want a website"

      File.binwrite(request, "A gr\xE8en theme.\n")
      status, _, err = run_cli(definitions, request)
      assert_equal [1, "#{request} isn't UTF-8 text: save it as UTF-8\n"], [status, err]
    end
  end

  def test_typing_a_text_and_stopping_with_ctrl_c
    Dir.mktmpdir do |dir|
      request = File.join(dir, "request.md")
      File.write(request, "The title is Hello World.\n")
      answers = File.join(dir, "answers.yml")
      args = [example("website/definitions.md"), request, "-y", "-a", answers, "-o", File.join(dir, "out.yml")]
      status, out, = run_cli(*args, input: "nope\ntype it\nMy site\n")
      assert_equal 0, status
      assert_includes out, "   Type a number from 1 to 3.\n"
      assert_includes out, "   Type the title: My site\n"
      assert_equal({ "title" => "My site" }, YAML.safe_load_file(File.join(dir, "out.yml")))
      assert_includes run_cli(*args)[1], "   Type the title: My site (saved answer)\n"

      input = Object.new
      def input.gets = raise(Interrupt)
      status = NLtoYAML::CLI.new(input:, out: StringIO.new, err: err = StringIO.new).run(args.first(2))
      assert_equal [130, "\nCancelled.\n"], [status, err.string]
    end
  end

  def test_choices_that_start_with_a_number_have_letters
    Dir.mktmpdir do |dir|
      definitions = File.join(dir, "definitions.md")
      request = File.join(dir, "request.md")
      File.write(definitions, "- The columns can be 2, 3 or 4.\n- The theme can be green or red.\n")
      File.write(request, "The columns are 7. The theme is gren. Now 4 columns.\n")
      status, out, err = run_cli(definitions, request, "-y", "-o", "-", input: "1\nb\n1\n3\nb\n")
      assert_equal [0, "---\ncolumns: 3\ntheme: green\n"], [status, out]
      assert_includes err, "     a) 2\n     b) 3\n     c) 4\n     d) leave it out\n   > 1\n"
      assert_includes err, "   > 1\n   Type a letter from a to d.\n   > b\n"
      assert_includes err, "     1) green\n     2) another theme\n     3) leave it out\n   > 1\n"
      assert_includes err, "     a) 4 (new)\n     b) 3 (earlier)\n   > 3\n   Type a letter from a to b.\n   > b\n"
    end
  end

  def test_what_was_skipped_implied_or_shared_is_said
    Dir.mktmpdir do |dir|
      request = File.join(dir, "request.md")
      File.write(request, "Hello there. Something with a forked tongue.\n")
      _, out, = run_cli(example("animals/definitions.md"), request, "-n", "-y", "-o", File.join(dir, "out.yml"))
      assert_includes out, "-- Hello there.\n   nothing to set, skipped\n"
      assert_includes out, "  The animal will be dragon.\n    !! because of the dragon's tongue\n"
      assert_includes out, "  The state will be living. (by default)\n"
      assert_includes out, %(  Skipped, nothing to set: "Hello there."\n)

      definitions = File.join(dir, "definitions.md")
      File.write(definitions, <<~MD)
        - The background colour can be white or black.
        - The text colour can be white or navy.
      MD
      assert_includes run_cli("check", definitions)[1],
                      %(  "white" fits both background colour and text colour: you'll be asked when it's unclear\n)
    end
  end

  def test_check_says_which_choice_a_setting_belongs_to
    Dir.mktmpdir do |dir|
      definitions = File.join(dir, "definitions.md")
      File.write(definitions, <<~MD)
        - The toppings can be any of cheese, ham or olives.
        - Ham can have a light smoke or a strong smoke.
      MD
      assert_includes run_cli("check", definitions)[1], "    only when toppings includes ham\n"
    end
    assert_includes run_cli("check", example("animals/definitions.md"))[1], "    only when animal is dragon\n"
  end

  def test_a_file_that_cannot_be_written_is_reported
    Dir.mktmpdir do |dir|
      out = File.join(dir, "nowhere", "out.yml")
      status, _, err = run_cli(example("website/definitions.md"), example("website/request.md"), "-n", "-y", "-o", out)
      assert_equal [1, "No such file or directory - #{out}\n"], [status, err]
    end
  end

  private

  # The newsletter example, with a quote that no setting is named for: "issue" isn't the subject prefix.
  def unclear_request(dir)
    path = File.join(dir, "request.md")
    request = File.read(example("newsletter/request.md"))
    File.write(path, request.sub("every subject should start", "every issue starts"))
    path
  end
end
