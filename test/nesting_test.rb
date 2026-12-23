require_relative "test_helper"

class NestingTest < Minitest::Test
  include ReaderHelpers

  def animals = @animals ||= NLtoYAML.load(File.join(EXAMPLES, "animals/definitions.md"))

  def request(text, *answers)
    NLtoYAML::Request.new(animals, ScriptedAsker.new(answers)).read(text)
  end

  def test_settings_that_belong_to_a_choice_lists_and_defaults
    assert_equal %w[animal dragon.tongue unicorn.powers zebra.stripes state], animals.settings.map(&:key)
    tongue = animals["dragon.tongue"]
    assert_equal({ "animal" => "dragon" }, tongue.only)
    assert_equal %w[forked normal], tongue.choices
    assert_equal "dragon's tongue", tongue.label
    powers = animals["unicorn.powers"]
    assert powers.many?
    assert_equal %w[fire water earth air], powers.choices
    assert_equal ["white on black", "black on white"], animals["zebra.stripes"].choices
    assert_nil animals["state"].only
    assert_equal "living", animals["state"].default
  end

  def test_unclear_definitions_say_how_to_fix_them
    definitions = NLtoYAML::Definitions.new(<<~MD)
      - An animal can be a dragon, a unicorn, or a zebra.
      - Zebras can be "white with black stripes" or "black with white stripes".
      - An animal is either living or dead. By default, it is living.
      - A griffin's beak can be sharp or blunt.
      - A phoenix's tail can be long or short.
      - A dragon can have wings or claws.
    MD
    assert_equal([
                   [%(Zebras can be "white with black stripes" or "black with white stripes".),
                    %("zebra" is a value of animal: say what these are, like "A zebra's … can be …". ) +
                      "For a setting of its own, give it a name that isn't a value."],
                   ["An animal is either living or dead.",
                    %(animal already has values (dragon, unicorn or zebra). To add to them, say "can also be". ) +
                      %(For another setting, give it a name, like "The animal's size can be …".)],
                   ["By default, it is living.", %("living" isn't one of the animal's values)],
                   ["A phoenix's tail can be long or short.",
                    %(don't know what "phoenix" is: the settings are about a griffin)],
                   ["A dragon can have wings or claws.",
                    %("dragon" is a value of animal: say what these are, like "A dragon's … can be …". ) +
                      "For a setting of its own, give it a name that isn't a value."]
                 ], definitions.problems.map { [_1.sentence, _1.message] })
  end

  def test_order_plurals_and_adding_values
    text = <<~MD
      - Dragons can have a forked tongue or a normal tongue.
      - The dragon's tongue is forked by default.
      - An animal can be a dragon or a zebra.
      - A zebra's tongue can be long or short.
      - The colour can be red or blue.
      - The colour can also be green.
    MD
    schema = NLtoYAML::Definitions.new(text).schema
    assert_equal %w[dragon.tongue animal zebra.tongue colour], schema.settings.map(&:key)
    assert_equal "forked", schema["dragon.tongue"].default
    assert_equal %w[red blue green], schema["colour"].choices
    problems = NLtoYAML::Definitions.new("#{text}- The tongue is long by default.\n").problems
    message = %(dragon's tongue and zebra's tongue are both called "tongue": say which, like "The dragon's tongue …")
    assert_equal [message], problems.map(&:message)
  end

  def test_a_default_can_be_marked_after_any_value
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - A dragon can have a forked tongue (by default) or a normal tongue.
      - An animal can be a dragon (by default) or a zebra.
      - A zebra's stripes can be "white on black" (by default) or "black on white".
      - The sizes can be any of small (by default), medium (by default) or large.
    MD
    assert_equal %w[dragon.tongue animal zebra.stripes sizes], schema.settings.map(&:key)
    assert_equal ["forked", "dragon", "white on black", %w[small medium]], schema.settings.map(&:default)

    r = NLtoYAML::Request.new(schema).read("Large size.")
    assert_equal({ "dragon" => { "tongue" => "forked" }, "animal" => "dragon", "sizes" => ["large"] }, r.config)
    assert_equal %w[animal dragon.tongue], r.defaulted
    r = NLtoYAML::Request.new(schema).read("A zebra.")
    assert_equal({ "animal" => "zebra", "zebra" => { "stripes" => "white on black" }, "sizes" => %w[small medium] },
                 r.config)
  end

  def test_requests_give_nested_yaml
    assert_equal({ "animal" => "unicorn", "unicorn" => { "powers" => %w[fire air] }, "state" => "living" },
                 request("I want a unicorn with fire and air powers.").config)
    dragon = request("A dead dragon with a forked tongue.")
    assert_equal({ "animal" => "dragon", "dragon" => { "tongue" => "forked" }, "state" => "dead" }, dragon.config)
    assert_empty dragon.defaulted
    assert_equal({ "animal" => "zebra", "zebra" => { "stripes" => "white on black" }, "state" => "living" },
                 request("A zebra with white on black stripes.").config)
  end

  def test_a_setting_that_belongs_to_a_choice_makes_it
    r = request("Something with a forked tongue.")
    assert_equal "dragon", r.values["animal"]
    assert_equal({ "animal" => "dragon.tongue" }, r.implied)
    assert_equal ["state"], r.defaulted
  end

  def test_another_choice_asks
    prompt = "The tongue is only for dragon, but the animal is unicorn. Which do you want?"
    r = request("A unicorn with a forked tongue.", 1)
    assert_equal({ "animal" => "unicorn", "state" => "living" }, r.config)
    r = request("A unicorn with a forked tongue.", 2)
    assert_equal({ "animal" => "dragon", "dragon" => { "tongue" => "forked" }, "state" => "living" }, r.config)
    r = request("I want a unicorn.\nIt has a forked tongue.")
    questions = r.problems.flat_map(&:problems).map { [_1.prompt, _1.choices] }
    assert_equal [[prompt, ["unicorn, without the tongue", "dragon, forked tongue"]]], questions
  end

  def test_answers_that_change_the_choice_leave_one_branch
    r = request("Something with a forked tongue and white on black stripes.", 2, 2)
    assert_equal({ "animal" => "zebra", "zebra" => { "stripes" => "white on black" }, "state" => "living" }, r.config)
    assert_empty r.implied
  end

  def test_choices_within_choices_in_a_settings_file
    Dir.mktmpdir do |dir|
      path = File.join(dir, "chain.rb")
      File.write(path, <<~RUBY)
        SETTINGS = {
          "animal" => { names: words(%w[animal]), values: words(%w[dragon zebra]) },
          "dragon.wings" => { names: words(%w[wings]), values: words(%w[feathered leathery]),
                              only: {"animal" => "dragon"} },
          "dragon.feathered.colour" => { names: words(%w[colour]), values: words(%w[red gold]),
                                         only: {"dragon.wings" => "feathered"} }
        }
      RUBY
      schema = NLtoYAML.load(path)
      r = NLtoYAML::Request.new(schema).read("A gold colour.")
      wings = { "wings" => "feathered", "feathered" => { "colour" => "gold" } }
      assert_equal({ "animal" => "dragon", "dragon" => wings }, r.config)
      r = NLtoYAML::Request.new(schema).read("A zebra with a gold colour.")
      assert_equal ["The wings are only for dragon, but the animal is zebra. Which do you want?"],
                   r.problems.flat_map(&:problems).map(&:prompt)
      r = NLtoYAML::Request.new(schema, ScriptedAsker.new([1])).read("A zebra with a gold colour.")
      assert_equal({ "animal" => "zebra" }, r.config)
    end
  end

  def test_lists_gather_across_sentences
    r = request("A unicorn with fire powers.\nAlso earth and water powers.\nBut no fire power.")
    assert_equal %w[earth water], r.values["unicorn.powers"]
    assert_empty r.problems
  end

  def test_excluding_all_but_one_value_picks_it
    r = request("A zebra, not dead.")
    assert_empty r.problems
    assert_equal "living", r.values["state"]
    refute_includes r.defaulted, "state"
  end

  def test_same_name_under_two_choices
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - An animal can be a dragon or a zebra.
      - A dragon can have a forked tongue or a normal tongue.
      - A zebra's tongue can be long or short.
    MD
    r = NLtoYAML::Request.new(schema).read("A zebra with a long tongue.")
    assert_equal({ "animal" => "zebra", "zebra" => { "tongue" => "long" } }, r.config)
    r = NLtoYAML::Request.new(schema).read("Something with a short tongue.")
    assert_equal({ "animal" => "zebra", "zebra" => { "tongue" => "short" } }, r.config)
  end

  def test_settings_files_keep_choices_lists_and_defaults
    Dir.mktmpdir do |dir|
      path = File.join(dir, "animals.rb")
      File.write(path, NLtoYAML::Writer.ruby(animals))
      again = NLtoYAML.load(path)
      fields = ->(s) { [s.key, s.phrase, s.names, s.values, s.many?, s.only, s.default] }
      assert_equal animals.settings.map(&fields), again.settings.map(&fields)
    end
  end

  def test_settings_files_with_wrong_links_are_refused
    Dir.mktmpdir do |dir|
      path = File.join(dir, "bad.rb")
      {
        %(only: {"pet" => "dragon"}) => "there's no setting pet",
        %(only: {"animal" => "griffin"}) => "griffin isn't a value of animal",
        %(default: "blue") => "the default blue isn't one of its values"
      }.each do |option, message|
        File.write(path, <<~RUBY)
          SETTINGS = {
            "animal" => { names: words(%w[animal]), values: words(%w[dragon zebra]) },
            "dragon.tongue" => { names: words(%w[tongue]), values: words(%w[forked]), #{option} }
          }
        RUBY
        error = assert_raises(NLtoYAML::Error) { NLtoYAML.load(path) }
        assert_includes error.message, message
      end
      File.write(path, <<~RUBY)
        SETTINGS = {
          "mode" => { names: words(%w[mode]), values: words(%w[colour mono]) },
          "colour" => { names: words(%w[colour]), values: words(%w[red blue]) },
          "colour.depth" => { names: words(%w[depth]), values: words(%w[deep flat]), only: {"mode" => "colour"} }
        }
      RUBY
      error = assert_raises(NLtoYAML::Error) { NLtoYAML.load(path) }
      assert_equal "colour.depth: colour is a setting, so nothing can go under it", error.message
    end
  end

  def test_the_command_lists_questions_about_choices_and_saves_nested_yaml
    Dir.mktmpdir do |dir|
      request = File.join(dir, "request.md")
      File.write(request, "A unicorn with a forked tongue.\n")
      cli = Object.new.extend(CLIHelpers)
      definitions = File.join(EXAMPLES, "animals/definitions.md")
      status, out, = cli.run_cli(definitions, request, "-n", "-o", File.join(dir, "out.yml"))
      assert_equal 1, status
      assert_includes out, "   needs an answer: The tongue is only for dragon, but the animal is unicorn."
      _, out, = cli.run_cli(definitions, File.join(EXAMPLES, "animals/request.md"), "-n", "-y", "-o", "-")
      assert_equal "---\nanimal: unicorn\nunicorn:\n  powers:\n  - fire\n  - air\nstate: living\n", out
    end
  end

  def test_the_guide_explains_choices_lists_and_defaults
    guide = NLtoYAML::Guide.markdown(animals)
    assert_includes guide, "## Dragon's tongue\n\n- Only when the animal is dragon.\n- Choose from forked or normal.\n"
    assert_includes guide, "- Choose one or more of fire, water, earth or air.\n"
    assert_includes guide, "- If you don't say: living.\n"
    example = guide[/For example:\n\n((?:    .*\n)+)/, 1].gsub(/^    /, "")
    assert_equal "The animal is dragon.\nThe dragon's tongue is forked.\nThe state is living.\n", example
  end

  def test_a_setting_can_belong_to_a_value_of_a_list
    pizza = NLtoYAML::Definitions.new(<<~MD).schema
      - The toppings can be any of cheese, ham or olives.
      - Ham can have a light smoke (by default) or a strong smoke.
    MD
    assert_equal({ "toppings" => "ham" }, pizza["ham.smoke"].only)
    read = ->(text) { NLtoYAML::Request.new(pizza).read(text).config }
    assert_equal({ "toppings" => %w[cheese ham], "ham" => { "smoke" => "strong" } }, read["Cheese and a strong smoke."])
    assert_equal({ "toppings" => %w[ham olives], "ham" => { "smoke" => "light" } }, read["Ham and olives."])
    assert_equal({ "toppings" => ["cheese"] }, read["Cheese only."])
    guide = NLtoYAML::Guide.markdown(pizza)
    assert_includes guide, "    The toppings are cheese and ham.\n    The ham's smoke is light.\n"
    assert_includes guide, "- Only when the toppings include ham.\n"
  end
end
