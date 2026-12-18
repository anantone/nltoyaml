require_relative "test_helper"

class BatchTest < Minitest::Test
  include CLIHelpers

  def with_requests
    Dir.mktmpdir do |dir|
      requests = File.join(dir, "requests")
      Dir.mkdir(requests)
      FileUtils.cp(example("website/definitions.md"), requests)
      File.write(File.join(requests, "alice.md"), %(I want a red theme with Liquid templates. The title is "Alice".\n))
      FileUtils.cp(example("website/tricky.md"), File.join(requests, "bob.md"))
      File.write(File.join(requests, "carol.md"), "Hello there.\n")
      yield requests, File.join(requests, "definitions.md")
    end
  end

  def test_every_request_gets_its_yaml_or_its_questions
    with_requests do |requests, definitions|
      status, out, = run_cli(definitions, requests)
      assert_equal 1, status
      assert_includes out, "ok alice.md: saved #{requests}/alice.yml"
      assert_includes out, "?? bob.md: 3 question(s) waiting in #{requests}/bob.answers.yml"
      assert_includes out, "-- carol.md: nothing to set"
      assert_includes out, "1 of 3 request(s) done."
      refute_includes out, "definitions.md"
      assert_equal({ "theme_colour" => "red", "template_engine" => "Liquid", "title" => "Alice" },
                   YAML.safe_load_file(File.join(requests, "alice.yml")))
      refute File.exist?(File.join(requests, "bob.yml"))
      refute File.exist?(File.join(requests, "alice.answers.yml"))
    end
  end

  def test_answered_questions_finish_on_the_next_run
    with_requests do |requests, definitions|
      run_cli(definitions, requests)
      bob = File.join(requests, "bob.answers.yml")
      answer(bob, "Which one did you mean?", "1")
      answer(bob, %(Did you mean "Hello World"?), %("Hello World"))
      answer(bob, %(What is "Leaf"?), "ignore it")
      File.delete(File.join(requests, "carol.md"))
      status, out, = run_cli(definitions, requests)
      assert_equal 0, status
      assert_includes out, "2 of 2 request(s) done."
      assert_equal "Hello World", YAML.safe_load_file(File.join(requests, "bob.yml"))["title"]
    end
  end

  def test_yaml_can_go_to_another_folder
    with_requests do |requests, definitions|
      out_dir = File.join(File.dirname(requests), "out")
      Dir.mkdir(out_dir)
      run_cli(definitions, requests, "-o", out_dir)
      assert File.exist?(File.join(out_dir, "alice.yml"))
      refute File.exist?(File.join(requests, "alice.yml"))
    end
  end

  def test_wrong_options_are_refused
    with_requests do |requests, definitions|
      assert_includes run_cli(definitions, requests, "-a", "x.yml")[2], "leave out -a"
      assert_includes run_cli(definitions, requests, "-o", "nowhere")[2], "-o should name a folder"
      empty = File.join(File.dirname(requests), "empty")
      Dir.mkdir(empty)
      assert_includes run_cli(definitions, empty)[2], "No requests"
    end
  end
end
