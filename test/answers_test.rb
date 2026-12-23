require_relative "test_helper"

class AnswersTest < Minitest::Test
  include CLIHelpers

  def tricky = example("website/tricky.md")
  def website = example("website/definitions.md")

  def test_open_questions_go_to_the_answers_file_with_their_choices
    Dir.mktmpdir do |dir|
      answers = File.join(dir, "answers.yml")
      status, _, err = run_cli(website, tricky, "-n", "-a", answers, "-o", File.join(dir, "out.yml"))
      assert_equal 1, status
      assert_includes err, "The questions are in #{answers}"
      text = File.read(answers)
      assert_includes text, "#   1) green\n  #   2) another theme colour\n  #   3) leave it out\n"
      assert_includes text, "type it (or write the text itself as the answer)"
      saved = YAML.safe_load(text)
      sentences = ["The theme should be gren.", "The title is Hello World.", %(I want a light green theme for "Leaf".)]
      assert_equal sentences, saved.keys
      assert(saved.values.flat_map(&:values).all?(&:nil?))
      refute File.exist?(File.join(dir, "out.yml"))
    end
  end

  def test_answers_written_in_the_file_finish_the_request
    Dir.mktmpdir do |dir|
      answers = File.join(dir, "answers.yml")
      out = File.join(dir, "out.yml")
      args = [website, tricky, "-n", "-y", "-a", answers, "-o", out]
      run_cli(*args)
      answer(answers, "Which theme colour did you mean?", "GREEN")
      answer(answers, %(Did you mean "Hello World"?), "Bob's site")
      answer(answers, %(What is "Leaf"?), "2")
      status, = run_cli(*args)
      assert_equal 0, status
      assert_equal({ "theme_colour" => "green", "template_engine" => "ERB", "title" => "Bob's site" },
                   YAML.safe_load_file(out))
      saved = YAML.safe_load_file(answers)
      assert_equal "green", saved["The theme should be gren."].values.first
      title = saved["The title is Hello World."]
      assert_equal "type it", title[%(The title has no quotes. Did you mean "Hello World"?)]
      assert_equal "Bob's site", title["Type the title:"]
      assert_equal "ignore it", saved[%(I want a light green theme for "Leaf".)][%(What is "Leaf"?)]
    end
  end

  def test_an_answer_that_fits_no_choice_stays_open
    Dir.mktmpdir do |dir|
      answers = File.join(dir, "answers.yml")
      args = [website, tricky, "-n", "-a", answers, "-o", File.join(dir, "out.yml")]
      run_cli(*args)
      answer(answers, "Which theme colour did you mean?", "purple")
      assert_equal 1, run_cli(*args).first
      assert_includes File.read(answers), "  # purple isn't one of the choices.\n"
    end
  end

  def test_an_answer_about_which_value_to_keep_that_fits_no_choice_stays_open
    Dir.mktmpdir do |dir|
      definitions = File.join(dir, "definitions.md")
      File.write(definitions, "- The theme can be green, red or blue.\n- The columns can be 2, 3 or 4.\n")
      request = File.join(dir, "request.md")
      File.write(request, "Use a red theme with 3 columns.\nUse a blue theme.\nActually 2 columns.\n")
      answers = File.join(dir, "answers.yml")
      args = [definitions, request, "-n", "-y", "-a", answers, "-o", "-"]
      assert_equal "---\ntheme: blue\ncolumns: 2\n", run_cli(*args)[1]
      File.write(answers, File.read(answers).sub("blue (new)", "purple").sub("2 (new)", "2"))
      status, out, err = run_cli(*args)
      assert_equal [1, ""], [status, out]
      assert_includes err, "2 sentence(s) still need an answer. Nothing saved."
      text = File.read(answers)
      assert_includes text, "  # purple isn't one of the choices.\n  # Choices:\n  #   1) blue (new)\n"
      assert_includes text, "  # '2' isn't one of the choices.\n  # Choices:\n  #   a) 2 (new)\n  #   b) 3 (earlier)\n"
      answer(answers, "The theme was red earlier.", "2")
      answer(answers, "The columns were 3 earlier.", "b")
      assert_equal "---\ntheme: red\ncolumns: 3\n", run_cli(*args)[1]
    end
  end

  def test_a_later_value_taken_by_default_is_saved_as_an_answer
    Dir.mktmpdir do |dir|
      request = File.join(dir, "request.md")
      File.write(request, "Use a red theme.\nUse a blue theme.\n")
      answers = File.join(dir, "answers.yml")
      args = [website, request, "-n", "-y", "-a", answers, "-o", "-"]
      _, out, = run_cli(*args)
      assert_includes out, "theme_colour: blue"
      prompt = "The theme colour was red earlier. Which one do you want?"
      assert_equal "blue (new)", YAML.safe_load_file(answers)["Use a blue theme."][prompt]
      refute_includes File.read(answers), "waiting"

      File.write(answers, File.read(answers).sub("blue (new)", "2"))
      _, out, = run_cli(*args)
      assert_includes out, "theme_colour: red"
    end
  end

  def test_odd_sentences_survive_the_file
    Dir.mktmpdir do |dir|
      path = File.join(dir, "answers.yml")
      answers = NLtoYAML::Answers.new(path)
      odd = ["I'd like a \"x\" theme.", "a: b", "# c", "- d", "yes", "1", "%s", "café “Leaf”"]
      odd.each { answers.leave_open(_1, "Which one?", %w[a b]) }
      answers.remember("done", "Which one?", "no")
      answers.save
      saved = YAML.safe_load_file(path)
      assert_equal odd + ["done"], saved.keys
      assert_equal "no", saved["done"]["Which one?"]
      assert_equal odd.size, answers.open_count
    end
  end

  def test_answers_are_read_as_they_are_written
    Dir.mktmpdir do |dir|
      definitions = File.join(dir, "definitions.md")
      File.write(definitions, <<~MD)
        - The newsletter can be on or off.
        - The start can be any text in quotes.
        - The title can be any text in quotes.
      MD
      request = File.join(dir, "request.md")
      File.write(request, "Turn the newsletter to something. The start is tomorrow. The title is Leaf.\n")
      answers = File.join(dir, "answers.yml")
      out = File.join(dir, "out.yml")
      args = [definitions, request, "-n", "-y", "-a", answers, "-o", out]
      run_cli(*args)
      answer(answers, "Which newsletter did you mean?", "on")
      answer(answers, %(Did you mean "tomorrow"?), "2026-12-25")
      answer(answers, %(Did you mean "Leaf"?), "Issue #5: the sequel")
      assert_equal 0, run_cli(*args).first
      assert_equal({ "newsletter" => "on", "start" => "2026-12-25", "title" => "Issue #5: the sequel" },
                   YAML.safe_load_file(out))
      assert_equal 0, run_cli(*args).first
      assert_equal "Issue #5: the sequel", YAML.safe_load_file(out)["title"]
    end
  end

  def test_an_answer_in_quotes_is_read_without_them
    Dir.mktmpdir do |dir|
      definitions = File.join(dir, "definitions.md")
      File.write(definitions, "- The title can be any text in quotes.\n- The folder can be any text in quotes.\n")
      request = File.join(dir, "request.md")
      File.write(request, "The title is Leaf. The folder is here.\n")
      answers = File.join(dir, "answers.yml")
      args = [definitions, request, "-n", "-y", "-a", answers, "-o", "-"]
      run_cli(*args)
      answer(answers, %(Did you mean "Leaf"?), %('It''s a "leaf"'))
      answer(answers, %(Did you mean "here"?), '"C:\qux"')
      2.times do
        assert_equal({ "title" => %(It's a "leaf"), "folder" => 'C:\qux' }, YAML.safe_load(run_cli(*args)[1]))
      end
    end
  end

  def test_long_sentences_fit_in_the_file
    Dir.mktmpdir do |dir|
      request = File.join(dir, "request.md")
      File.write(request, "The theme should be gren #{"and I mean it " * 90}now.\n")
      answers = File.join(dir, "answers.yml")
      args = [website, request, "-n", "-y", "-a", answers, "-o", "-"]
      run_cli(*args)
      answer(answers, "Which theme colour did you mean?", "1")
      status, out, = run_cli(*args)
      assert_equal [0, "---\ntheme_colour: green\n"], [status, out]
    end
  end

  def test_a_line_that_is_neither_a_sentence_nor_a_question_is_reported
    Dir.mktmpdir do |dir|
      answers = File.join(dir, "answers.yml")
      File.write(answers, "# A comment.\nThe theme should be gren.:\n  no colon here\n")
      status, _, err = run_cli(website, tricky, "-n", "-a", answers, "-o", "-")
      assert_equal 1, status
      assert_equal "#{answers}, line 3: expected a sentence or a question, then a colon\n", err
      File.write(answers, "  Which one?: green\n")
      assert_includes run_cli(website, tricky, "-n", "-a", answers, "-o", "-")[2], "#{answers}, line 1: expected"
    end
  end

  def test_a_text_to_type_is_asked_for_in_the_file
    Dir.mktmpdir do |dir|
      request = File.join(dir, "request.md")
      File.write(request, "The title is Hello World.\n")
      answers = File.join(dir, "answers.yml")
      args = [website, request, "-n", "-y", "-a", answers, "-o", "-"]
      run_cli(*args)
      answer(answers, %(Did you mean "Hello World"?), "type it")
      assert_equal 1, run_cli(*args).first
      assert_includes File.read(answers), "  # Type the answer.\n  'Type the title:':\n"
      answer(answers, "Type the title:", %("Leaf" and "Twig"))
      assert_equal %(---\ntitle: '"Leaf" and "Twig"'\n), run_cli(*args)[1]
    end
  end

  def test_choices_that_start_with_a_number_have_letters_in_the_file
    Dir.mktmpdir do |dir|
      definitions = File.join(dir, "definitions.md")
      File.write(definitions, "- The columns can be 2, 3 or 4.\n- The year can be any text in quotes.\n")
      request = File.join(dir, "request.md")
      File.write(request, "The columns are 7. The year is 2026.\n")
      answers = File.join(dir, "answers.yml")
      args = [definitions, request, "-n", "-y", "-a", answers, "-o", "-"]
      run_cli(*args)
      assert_includes File.read(answers), "  #   a) 2\n  #   b) 3\n  #   c) 4\n  #   d) leave it out\n"
      answer(answers, "Which columns did you mean?", "1")
      answer(answers, %(Did you mean "2026"?), "2")
      assert_equal 1, run_cli(*args).first
      assert_includes File.read(answers), "  # '1' isn't one of the choices.\n"
      answer(answers, "Which columns did you mean?", "b")
      assert_equal "---\ncolumns: 3\nyear: '2'\n", run_cli(*args)[1]
    end
  end

  def test_only_choices_that_start_with_a_number_get_letters
    [%w[2 3 4], %w[-10 none], %w[1.5 big], %w[16:9 4:3], ["green", "2 (new)"], [%("2026"), "type it"]].each do |choices|
      assert_equal %w[a b c].first(choices.size), NLtoYAML.marks(choices), choices.inspect
    end
    [%w[green red], ["columns: 2", "title"], %w[A4 A3], ["both", "ignore it"]].each do |choices|
      assert_equal %w[1 2], NLtoYAML.marks(choices), choices.inspect
    end
    assert_equal %w[z aa ab], NLtoYAML.marks(("1".."28").to_a).last(3)
  end

  def test_a_file_can_start_like_any_yaml_file
    Dir.mktmpdir do |dir|
      request = File.join(dir, "request.md")
      File.write(request, "The theme should be gren.\n")
      answers = File.join(dir, "answers.yml")
      File.write(answers, <<~YAML)
        ---
        The theme should be gren.:
          I don't know "gren". Which theme colour did you mean?: green
      YAML
      assert_equal "---\ntheme_colour: green\n", run_cli(website, request, "-n", "-y", "-a", answers, "-o", "-")[1]
    end
  end
end
