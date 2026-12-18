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
      answer(answers, "Which one did you mean?", "GREEN")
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
      answer(answers, "Which one did you mean?", "purple")
      assert_equal 1, run_cli(*args).first
      assert_includes File.read(answers), "  # purple isn't one of the choices.\n"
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
end
