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
      answer(bob, "Which theme colour did you mean?", "1")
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

  def test_a_file_that_cannot_be_read_does_not_stop_the_others
    with_requests do |requests, definitions|
      File.write(File.join(requests, "bob.answers.yml"), "oops\n")
      File.binwrite(File.join(requests, "dan.md"), "A gr\xE8en theme.\n")
      status, out, = run_cli(definitions, requests)
      assert_equal 1, status
      assert_includes out, "ok alice.md: saved #{requests}/alice.yml"
      assert_includes out, "!! bob.md: #{requests}/bob.answers.yml, line 1: expected a sentence or a question"
      assert_includes out, "!! dan.md: #{requests}/dan.md isn't UTF-8 text: save it as UTF-8"
      assert_includes out, "1 of 4 request(s) done."
      assert_includes out, "Fix the files marked !!, then run the same command again."
    end
  end

  def test_a_file_that_may_not_be_read_does_not_stop_the_others
    skip "nothing is closed to root" if Process.uid.zero?
    with_requests do |requests, definitions|
      File.chmod(0o000, File.join(requests, "bob.md"))
      status, out, = run_cli(definitions, requests)
      assert_equal 1, status
      assert_includes out, "ok alice.md: saved #{requests}/alice.yml"
      assert_includes out, "!! bob.md: #{requests}/bob.md can't be read: permission denied"
    ensure
      File.chmod(0o644, File.join(requests, "bob.md"))
    end
  end

  def test_a_folder_name_is_not_a_pattern
    Dir.mktmpdir do |dir|
      requests = File.join(dir, "requests [2026]")
      Dir.mkdir(requests)
      FileUtils.cp(example("website/request.md"), File.join(requests, "alice.md"))
      status, out, = run_cli(example("website/definitions.md"), requests)
      assert_equal 0, status
      assert_includes out, "1 of 1 request(s) done."
    end
  end
end
