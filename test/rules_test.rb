require_relative "test_helper"

class RulesTest < Minitest::Test
  include CLIHelpers

  def tree = @tree ||= NLtoYAML.load(File.join(EXAMPLES, "tree/definitions.md"))

  def request(text, *answers, schema: tree)
    NLtoYAML::Request.new(schema, ScriptedAsker.new(answers)).read(text)
  end

  def prompt = "The state is leafless, which has no leaves. Which do you want?"

  def test_the_definitions
    assert_equal %w[state leaves], tree.settings.map(&:key)
    assert_equal ["with leaves", "leafless"], tree["state"].choices
    assert_equal "with leaves", tree["state"].default
    assert_equal({ "state" => ["leafless"] }, tree["leaves"].never)
  end

  def test_rule_forms_and_mistakes
    definitions = NLtoYAML::Definitions.new(<<~MD)
      - A tree's state can be with leaves, bare or leafless (by default).
      - A tree's leaves can be green or red.
      - A leafless tree has no leaves.
      - A bare tree cannot have leaves.
      - A pine's needles can be long or short.
      - A tree's bark can be smooth (by default) or rough (by default).
      - A purple tree has no leaves.
    MD
    assert_equal({ "state" => %w[leafless bare] }, definitions.instance_variable_get(:@settings)["leaves"].never)
    assert_equal [
      %(don't know what "pine" is: the settings are about a tree),
      "only one of the values can be the default",
      %(say which value doesn't have leaves, like "A leafless tree has no leaves.")
    ], definitions.problems.map(&:message)
  end

  def test_breaking_the_rule_asks
    r = request("A leafless tree with red leaves.")
    questions = r.problems.flat_map(&:problems).map { [_1.prompt, _1.choices] }
    assert_equal [[prompt, ["leafless, without the leaves", "with leaves, red leaves"]]], questions
    assert_equal({ "state" => "leafless" }, request("A leafless tree with red leaves.", 1).config)
    assert_equal({ "state" => "with leaves", "leaves" => "red" }, request("A leafless tree with red leaves.", 2).config)
  end

  def test_keeping_the_rule_needs_no_question
    assert_equal({ "state" => "with leaves", "leaves" => "red" }, request("A tree with red leaves.").config)
    assert_equal({ "state" => "leafless" }, request("A leafless tree.").config)
    assert_equal({ "state" => "with leaves" }, request("A tree with leaves.").config)
    assert_equal({ "state" => "with leaves", "leaves" => "red" }, request("Red leaves, not leafless.").config)
  end

  def test_defaults_give_way
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - A tree's state can be with leaves or leafless (by default).
      - A tree's leaves can be green or red (by default).
      - A leafless tree does not have leaves.
    MD
    r = request("Green leaves.", schema:)
    assert_equal({ "state" => "with leaves", "leaves" => "green" }, r.config)
    assert_equal({ "state" => "leaves" }, r.implied)
    r = request("A tree.", schema:)
    assert_equal({ "state" => "leafless" }, r.config)
    assert_empty r.problems
  end

  def test_settings_files_and_the_command
    Dir.mktmpdir do |dir|
      path = File.join(dir, "tree.rb")
      File.write(path, NLtoYAML::Writer.ruby(tree))
      assert_equal({ "state" => ["leafless"] }, NLtoYAML.load(path)["leaves"].never)
      File.write(path, File.read(path).sub(%(never: {"state" => ["leafless"]}), %(never: {"state" => ["dead"]})))
      assert_includes assert_raises(NLtoYAML::Error) { NLtoYAML.load(path) }.message, "dead isn't a value of state"

      _, out, = run_cli("check", example("tree/definitions.md"))
      assert_includes out, "    not when state is leafless\n"
      _, _, err = run_cli(example("tree/definitions.md"), example("tree/request.md"), "-n", "-o", "-")
      assert_includes err, "   needs an answer: #{prompt}"
      assert_includes NLtoYAML::Guide.markdown(tree), "## Leaves\n\n- Not when the state is leafless.\n"
    end
  end

  def plans
    @plans ||= NLtoYAML::Definitions.new(<<~MD).schema
      - The plan can be free, team or business.
      - The trial can be short or long.
      - The support can be email or phone.
      - A free plan has no support.
      - A team plan has no trial.
      - A business plan has no trial.
    MD
  end

  def test_an_answer_can_break_another_rule_which_asks_in_turn
    asker = ScriptedAsker.new([2, 1])
    r = NLtoYAML::Request.new(plans, asker).read("A free plan with phone support and a long trial.")
    assert_equal [["The plan is free, which has no support. Which do you want?",
                   ["free, without the support", "team, phone support", "business, phone support"]],
                  ["The plan is team, which has no trial. Which do you want?",
                   ["team, without the trial", "free, long trial"]]], asker.asked
    assert_equal({ "plan" => "team", "support" => "phone" }, r.config)
  end

  def test_a_question_is_asked_once_then_the_setting_goes
    asker = ScriptedAsker.new([2, 2])
    r = NLtoYAML::Request.new(plans, asker).read("A free plan with phone support and a long trial.")
    assert_equal 2, asker.asked.size
    assert_equal({ "plan" => "free", "trial" => "long" }, r.config)
    assert_empty r.problems
  end

  def test_a_rule_cannot_be_about_a_list
    definitions = NLtoYAML::Definitions.new(<<~MD)
      - The toppings can be any of cheese, ham or olives.
      - The crust can be thin or thick.
      - A ham pizza has no crust.
    MD
    assert_equal ["toppings takes several values, so a rule can't be about it"], definitions.problems.map(&:message)
    Dir.mktmpdir do |dir|
      path = File.join(dir, "pizza.rb")
      File.write(path, <<~RUBY)
        SETTINGS = {
          "toppings" => { names: words(%w[toppings]), values: words(%w[cheese ham]), many: true },
          "crust" => { names: words(%w[crust]), values: words(%w[thin thick]), never: {"toppings" => ["ham"]} }
        }
      RUBY
      error = assert_raises(NLtoYAML::Error) { NLtoYAML.load(path) }
      assert_equal "crust: toppings takes several values, so a rule can't be about it", error.message
    end
  end
end
