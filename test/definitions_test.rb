require_relative "test_helper"

class DefinitionsTest < Minitest::Test
  def test_website_definitions
    schema = NLtoYAML.load(File.join(EXAMPLES, "website/definitions.md"))
    assert_equal %w[theme_colour template_engine title], schema.settings.map(&:key)

    theme = schema["theme_colour"]
    assert_equal ["theme colour", "colour", "color", "theme"], theme.names
    assert_equal %w[green red blue orange purple yellow black white], theme.choices
    assert theme.qualifiers

    engine = schema["template_engine"]
    assert_equal %w[ERB Serbea Liquid], engine.choices
    assert_equal "ERB", engine.values["embedded ruby"]

    title = schema["title"]
    assert title.quoted?
    assert_equal %w[title called named name], title.names
  end

  def test_values_can_have_several_words_and_other_words
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The layout can be one column, two columns or "grid".
      - Single means one column.
      - The footer can be anything.
    MD
    assert_equal ["one column", "two columns", "grid"], schema["layout"].choices
    assert_equal "one column", schema["layout"].values["single"]
    assert schema["footer"].quoted?
  end

  def test_two_definitions_in_one_sentence
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The size can be small, medium or large; the shape can be round or square.
      - Tiny means small, and huge means large.
      - The accent can be green, red or blue, in any shade.
    MD
    assert_equal %w[small medium large], schema["size"].choices
    assert_equal %w[round square], schema["shape"].choices
    assert_equal "small", schema["size"].values["tiny"]
    assert_equal "large", schema["size"].values["huge"]
    assert_equal %w[green red blue], schema["accent"].choices
    assert schema["accent"].qualifiers
  end

  def test_shared_head_words_are_not_added_as_names
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The background colour can be white or black.
      - The text colour can be white or black.
    MD
    assert_equal ["background colour"], schema["background_colour"].names
    assert_equal [["white", schema["background_colour"], schema["text_colour"]],
                  ["black", schema["background_colour"], schema["text_colour"]]], schema.shared_values
  end

  def test_a_value_of_another_setting_is_not_added_as_a_name
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The mode can be depth or light.
      - The background light can be on or off.
      - The plan can be power or eco.
      - A unicorn's powers can be any of fire or air.
    MD
    assert_equal ["background light"], schema["background_light"].names
    named = ->(text) { schema.mentions(text).flat_map(&:settings).map(&:key) }
    assert_equal %w[mode plan], named["The mode is light and the plan is power."]
    assert_equal %w[background_light powers], named["The background light is on, with fire powers."]

    called = NLtoYAML::Definitions.new(<<~MD).schema
      - The mode can be depth or light.
      - The background light can be on or off.
      - The background light is also called the light.
    MD
    assert_equal ["background light", "light"], called["background_light"].names
  end

  def test_problems_are_reported_per_sentence
    definitions = NLtoYAML::Definitions.new(<<~MD)
      - Blah blah.
      - Teal means blue.
      - The colour is also called hue.
      - Shades are fine.
      - The title can be any text in quotes.
      - The title can also be red.
      - The size can be small or large.
      - Big means small.
      - Big means large.
    MD
    assert_equal([
                   ["Blah blah.", %(not understood, try something like "The colour can be green or red.")],
                   ["Teal means blue.", %(don't know what "blue" is)],
                   ["The colour is also called hue.", %(don't know which setting "colour" is)],
                   ["Shades are fine.", "say which setting the shades are for"],
                   ["The title can also be red.", "title takes any text in quotes"],
                   ["Big means large.", %("Big" already means small)]
                 ], definitions.problems.map { [_1.sentence, _1.message] })
    assert_raises(NLtoYAML::Error) { NLtoYAML::Definitions.new("Hello.").schema }
  end

  def test_a_value_of_two_settings_cannot_have_its_own_settings_unless_named
    definitions = NLtoYAML::Definitions.new(<<~MD)
      - The background can be white or black.
      - The text can be white or black.
      - White can have a thin edge or a thick edge.
    MD
    assert_equal [%("white" is a value of background and text: say which)], definitions.problems.map(&:message)
  end

  def test_loading_a_file_with_problems_lists_them
    Dir.mktmpdir do |dir|
      path = File.join(dir, "definitions.md")
      File.write(path, "- Blah blah.\n- The size can be big.\n- Teal means blue.\n")
      error = assert_raises(NLtoYAML::Error) { NLtoYAML.load(path) }
      assert_equal <<~TEXT.chomp, error.message
        Blah blah. (not understood, try something like "The colour can be green or red.")
        Teal means blue. (don't know what "blue" is)
      TEXT
    end
  end

  def test_any_kind_of_space_goes_between_the_words_of_a_definition
    schema = NLtoYAML::Definitions.new("- The theme\u00A0colour can\u00A0be green or dark\u2009red.\n").schema
    assert_equal "theme_colour", schema.settings.first.key
    assert_equal({ "green" => "green", "dark red" => "dark red" }, schema["theme_colour"].values)
  end

  def test_names_with_accents_have_their_plural
    schema = NLtoYAML::Definitions.new("- The café can be open or closed.\n").schema
    assert_equal 1, schema.mentions("Both cafés are open.").size
    assert_empty schema.mentions("The cafétéria is open.")
  end

  def test_a_colon_can_come_before_the_values
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The size can be: small, medium or large.
      - The format is one of: HTML, text.
    MD
    assert_equal [%w[small medium large], %w[HTML text]], schema.settings.map(&:choices)
  end

  def test_what_a_thing_can_have_is_a_setting_of_its_own
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - A pizza can have several toppings: cheese, ham or olives.
      - A pizza can have one or more sauces: tomato or cream.
      - The pizza can be thin or thick.
      - By default, the toppings are cheese.
    MD
    assert_equal %w[toppings sauces pizza], schema.settings.map(&:key)
    assert_equal [true, true, false], schema.settings.map(&:many?)
    assert_equal ["cheese"], schema["toppings"].default
    ["multiple extras", "more than one extra", "at least one extra"].each do |words|
      extras = NLtoYAML::Definitions.new("- A pizza can have #{words}: egg or rocket.\n").schema.settings.first
      assert_equal [words.split.last, %w[egg rocket], true], [extras.key, extras.choices, extras.many?], words
    end

    other = NLtoYAML::Definitions.new("- A tree's state can be bare or leafy.\n- A bird can have several songs: a.\n")
    assert_equal [%(don't know what "bird" is: the settings are about a tree)], other.problems.map(&:message)
    assert_empty NLtoYAML::Definitions.new(<<~MD).problems
      - A pizza can have several toppings: cheese or ham.
      - The pizza can be thin or thick.
      - A tree's state can be bare or leafy.
    MD
  end

  def test_words_before_a_colon_that_name_nothing
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The menu can have several of these: soup, salad or bread.
      - The sides can have any of the following: rice or chips.
      - The size can be one of these: small or large.
      - The crust can have several possible values: thin or thick.
      - The sauce can have one or more options: tomato or cream.
      - The theme can be one or more colours: red, green or blue.
      - The page can have one of two layouts: grid or list.
    MD
    assert_equal %w[menu sides size crust sauce theme page], schema.settings.map(&:key)
    assert_equal [true, true, false, true, true, true, false], schema.settings.map(&:many?)
  end

  def test_the_word_all_the_values_end_with_names_what_a_thing_has
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - A pizza can have a thin crust (by default) or a thick crust.
      - A pizza must have a small size or a large size.
      - A pizza can also have a stuffed crust.
      - A pizza may have several red sauces or white sauces.
      - A thin pizza has no size.
      - By default, the sauces are red.
    MD
    assert_equal %w[crust size sauces], schema.settings.map(&:key)
    assert_equal [%w[thin thick stuffed], %w[small large], %w[red white]], schema.settings.map(&:choices)
    assert_equal ["thin", nil, ["red"]], schema.settings.map(&:default)
    assert_equal [false, false, true], schema.settings.map(&:many?)
    assert_equal({ "crust" => ["thin"] }, schema["size"].never)

    named = NLtoYAML::Definitions.new(<<~MD).schema
      - A pizza can have a thin crust or a thick crust.
      - The crust is also called the base.
      - Slim means thin.
      - By default, a pizza's crust is thick.
    MD
    crust = named["crust"]
    assert_equal [%w[crust base], "thin", "thick"], [crust.names, crust.values["slim"], crust.default]

    settings = ->(line) { NLtoYAML::Definitions.new("- #{line}\n").schema.settings.map { [_1.key, _1.names, _1.values] } }
    assert_equal settings["A pizza's crust can be thin or thick."],
                 settings["A pizza can have a thin crust or a thick crust."]

    other = NLtoYAML::Definitions.new(<<~MD)
      - A tree's leaves can be green or red.
      - A tree can have a smooth bark or a rough bark.
      - A branch can have a long twig or a short twig.
    MD
    assert_equal([["A branch can have a long twig or a short twig.",
                   %(don't know what "branch" is: the settings are about a tree)]],
                 other.problems.map { [_1.sentence, _1.message] })
  end

  def test_a_word_that_is_something_else_keeps_the_sentence_about_its_subject
    pizza = "A pizza can have a thin crust or a thick crust."
    footer = "The footer can have a short text or a long text."
    {
      ["The format can be HTML or text.", footer] => %w[footer format],
      ["The format can be HTML or plain.", "Text means plain.", footer] => %w[footer format],
      ["The size can be small or large.", "A pizza can have a small size or a large size."] => %w[pizza size],
      ["The dough can be white or brown.", "The dough is also called the crust.", pizza] => %w[dough pizza],
      [pizza, "The pizza is also called the pie."] => %w[pizza],
      [pizza, "Pie means the pizza."] => %w[pizza],
      [pizza, "By default, the pizza is thin crust."] => %w[pizza],
      ["The size can be small or large.", pizza, "A small size has no pizza."] => %w[pizza size],
      [pizza, "The crust can have a soft edge or a hard edge."] => %w[crust pizza],
      [pizza, "A pie can have a flaky crust or a soft crust."] => %w[pie pizza],
      [pizza, "A menu can have a crust style or a grid style."] => %w[pizza style],
      ["A green can have a small leaf or a green leaf."] => %w[green],
      ["The animal can be a dragon or a zebra.", "A dragon's tongue can be forked or normal.",
       "A lizard can have a long tongue or a short tongue."] => %w[animal dragon.tongue lizard],
      ["A tree's leaves can be green or red.", "A branch can have a long leaf or a short leaf."] => %w[branch leaves],
      ["A page can have a front page or a back page."] => %w[page],
      ["A pizza can have a thin crust, a thick crust or extra cheese."] => %w[pizza],
      ["A pizza can have a stuffed crust."] => %w[pizza],
      ["A pizza can have a stuffed crust.", "A pie can have a flaky crust or a soft crust."] => %w[crust pizza],
      ["The page can have a dark mode.", "The footer can have a contact form."] => %w[footer page],
      ["The page can have one of two layouts: a wide grid or a narrow grid."] => %w[page],
      ['A pizza can have "thin crust" or "thick crust".'] => %w[pizza],
      ["A pizza can be a thin crust or a thick crust."] => %w[pizza]
    }.each do |sentences, keys|
      [sentences, sentences.reverse].each do |lines|
        definitions = NLtoYAML::Definitions.new(lines.map { "- #{_1}\n" }.join)
        assert_empty definitions.problems, lines.join(" ")
        assert_equal keys, definitions.schema.settings.map(&:key).sort, lines.join(" ")
      end
    end

    page = NLtoYAML::Definitions.new("- A page can have a front page or a back page.\n").schema["page"]
    assert_equal ["front page", "back page"], page.choices
    extra = NLtoYAML::Definitions.new("- #{pizza}\n- A pizza can also have extra cheese.\n").schema["pizza"]
    assert_equal ["thin crust", "thick crust", "extra cheese"], extra.choices

    wrong = NLtoYAML::Definitions.new("- #{pizza}\n- By default, the pizza is thin.\n")
    assert_equal [%("thin" isn't one of the pizza's values)], wrong.problems.map(&:message)

    taken = NLtoYAML::Definitions.new("- The pizza can be small or large.\n- #{pizza}\n")
    assert_equal [pizza], taken.problems.map(&:sentence)
    assert_match(/\Apizza already has values \(small or large\)/, taken.problems.first.message)
  end

  def test_a_sentence_that_counts_on_the_values_as_written_keeps_them_whole
    pizza = "A pizza can have a thin crust or a thick crust."
    whole = { "pizza" => ["thin crust", "thick crust"] }
    edge = whole.merge("thick_crust.edge" => %w[stuffed plain])
    {
      [pizza, "A thick crust can have a stuffed edge or a plain edge."] => edge,
      [pizza, "A thick crust's edge can be stuffed or plain."] => edge,
      [pizza, "The thin can be crispy or soft."] => whole.merge("thin" => %w[crispy soft]),
      ["The room can be zebra or plain.", "A page can have a red tail or a zebra tail.",
       "A zebra's stripes can be thin or wide."] =>
        { "room" => %w[zebra plain], "page" => ["red tail", "zebra tail"], "zebra.stripes" => %w[thin wide] }
    }.each do |sentences, settings|
      sentences.permutation.each do |lines|
        definitions = NLtoYAML::Definitions.new(lines.map { "- #{_1}\n" }.join)
        assert_empty definitions.problems, lines.join(" ")
        assert_equal settings, definitions.schema.settings.to_h { [_1.key, _1.choices] }, lines.join(" ")
      end
    end

    meant = NLtoYAML::Definitions.new("- #{pizza}\n- Deep pan means thick crust.\n").schema["pizza"]
    assert_equal "thick crust", meant.values["deep pan"]
    usual = NLtoYAML::Definitions.new("- #{pizza}\n- By default, it is thin crust.\n").schema["pizza"]
    assert_equal "thin crust", usual.default
  end

  def test_a_part_is_read_after_what_it_belongs_to_wherever_it_is
    {
      ["A pizza's crust can be thin or thick.", "The crust's edge can be soft or hard.",
       "The edge's colour can be pale or dark."] =>
        { "crust" => %w[thin thick], "edge" => %w[soft hard], "colour" => %w[pale dark] },
      ["A pizza can have a thin crust or a thick crust.", "The crust's edge can be soft or hard."] =>
        { "crust" => %w[thin thick], "edge" => %w[soft hard] },
      ["A pizza can have a thin crust or a thick crust.", "Thin can have a crispy edge or a soft edge."] =>
        { "crust" => %w[thin thick], "thin.edge" => %w[crispy soft] },
      ["A tree's leaves can be green or red.", "The leaves' veins can be thick or thin."] =>
        { "leaves" => %w[green red], "veins" => %w[thick thin] },
      ["A zoo's animal can be a dragon or a zebra.", "A dragon can have a forked tongue or a normal tongue.",
       "The tongue's tip can be sharp or round."] =>
        { "animal" => %w[dragon zebra], "dragon.tongue" => %w[forked normal], "tip" => %w[sharp round] },
      ["A pizza can have several toppings: cheese, ham or olives.", "Ham can have a light smoke or a strong smoke."] =>
        { "toppings" => %w[cheese ham olives], "ham.smoke" => %w[light strong] },
      ["A zoo's animal can be a dragon or a zebra.", "A dragon can have a forked tongue.",
       "The tongue's tip can be sharp or round."] =>
        { "animal" => %w[dragon zebra], "dragon.tongue" => %w[forked], "tip" => %w[sharp round] }
    }.each do |sentences, settings|
      sentences.permutation.each do |lines|
        definitions = NLtoYAML::Definitions.new(lines.map { "- #{_1}\n" }.join)
        assert_empty definitions.problems, lines.join(" ")
        assert_equal settings, definitions.schema.settings.to_h { [_1.key, _1.choices] }, lines.join(" ")
      end
    end

    early = NLtoYAML::Definitions.new("- A tree's leaves can also be orange.\n- A tree's leaves can be green or red.\n")
    assert_equal ["A tree's leaves can be green or red."], early.problems.map(&:sentence)
  end

  def test_a_sentence_about_the_same_setting_keeps_its_place
    added = NLtoYAML::Definitions.new(<<~MD)
      - The crust's edge can be soft or hard.
      - A pizza's edge can also be wavy.
      - A pizza's crust can be thin or thick.
    MD
    assert_empty added.problems
    assert_equal %w[soft hard wavy], added.schema["edge"].choices

    waiting = NLtoYAML::Definitions.new(<<~MD)
      - A tree's leaves can be green or red.
      - The glow can be soft or hard.
      - The glow can also be dim.
      - A lamp's light can be glow or beam.
    MD
    assert_equal ["A lamp's light can be glow or beam."], waiting.problems.map(&:sentence)
    assert_equal %w[soft hard dim], waiting.schema["glow"].choices
  end

  def test_a_sentence_whose_subject_is_a_value_is_about_that_value_wherever_it_is
    light = "The light can be on or off."
    own = "For a setting of its own, give it a name that isn't a value."
    {
      ["The mode can be depth or light.", light] => "mode",
      ["A page's mode can be depth or light.", light] => "mode",
      ["A page can have several modes: depth or light.", light] => "modes",
      ["The crust's edge can be light or soft.", light] => "edge",
      ["A soft can have several formats: light.", "The light can be soft or hard."] => "formats",
      ["The animal can be a dragon or a zebra.", "A dragon can have a soft light or a hard light.",
       "A soft can have a red glow or a blue glow.", "The hard can be on or off."] => "dragon's light"
    }.each do |sentences, setting|
      value = sentences.last[/\AThe (\w+)/, 1]
      message = %("#{value}" is a value of #{setting}: say what these are, like "A #{value}'s … can be …". #{own})
      sentences.permutation.each do |lines|
        problems = NLtoYAML::Definitions.new(lines.map { "- #{_1}\n" }.join).problems
        assert_equal [[sentences.last, message]], problems.map { [_1.sentence, _1.message] }, lines.join(" ")
      end
    end

    {
      ["The mode can be depth or light.", "The room light can be on or off."] =>
        { "mode" => %w[depth light], "room_light" => %w[on off] },
      ["A page's mode can be depth or light.", "A light's glow can be soft or hard."] =>
        { "mode" => %w[depth light], "light.glow" => %w[soft hard] },
      ["A zoo's animal can be a dragon or a zebra.", "A dragon can have a forked tongue or a normal tongue.",
       "A forked's tip can be sharp or round."] =>
        { "animal" => %w[dragon zebra], "dragon.tongue" => %w[forked normal], "dragon.forked.tip" => %w[sharp round] }
    }.each do |sentences, settings|
      sentences.permutation.each do |lines|
        definitions = NLtoYAML::Definitions.new(lines.map { "- #{_1}\n" }.join)
        assert_empty definitions.problems, lines.join(" ")
        assert_equal settings, definitions.schema.settings.to_h { [_1.key, _1.choices] }, lines.join(" ")
      end
    end
  end

  def test_sentences_that_lean_on_each_other_are_read_in_the_order_written
    read = ->(lines) { NLtoYAML::Definitions.new(lines.map { "- #{_1}\n" }.join).schema.settings.to_h { [_1.key, _1.choices] } }
    {
      ["A tree's leaves can be green or red.", "The leaves' shape can be a tree or a heart."] =>
        [{ "leaves" => %w[green red], "shape" => %w[tree heart] },
         { "shape" => %w[tree heart], "tree.leaves" => %w[green red] }],
      ["A zoo's animal can be a dragon or a zebra.", "A dragon can have a small zoo or a big zoo."] =>
        [{ "animal" => %w[dragon zebra], "dragon.zoo" => %w[small big] },
         { "dragon" => ["small zoo", "big zoo"], "animal" => %w[dragon zebra] }],
      ["A dragon's food can be knight or sheep.", "A knight's pet can be a dragon or a dog."] =>
        [{ "food" => %w[knight sheep], "knight.pet" => %w[dragon dog] },
         { "pet" => %w[dragon dog], "dragon.food" => %w[knight sheep] }]
    }.each do |sentences, (written, turned)|
      assert_equal written, read[sentences], sentences.join(" ")
      assert_equal turned, read[sentences.reverse], sentences.reverse.join(" ")
    end
  end

  def test_a_value_in_quotes_is_kept_as_written_without_the_article_before_it
    {
      'The title can be a "big one" or a "small one".' => ["big one", "small one"],
      'The size can be either "big one" or "small one".' => ["big one", "small one"],
      "The stripes can be the “white on black” or the “black on white”." => ["white on black", "black on white"],
      'The grade can be A, B or an "A plus".' => ["A", "B", "A plus"],
      'The grade can be A or "C plus".' => ["A", "C plus"],
      'The title can be "The Daily News", "Either Way" or "one of us".' =>
        ["The Daily News", "Either Way", "one of us"],
      "The title can be the news, a day or either way." => %w[news day way],
      "The size can be either a small or a large." => %w[small large],
      "The size can be one of a small or a large." => %w[small large],
      "The group can be either the A team or the B team." => ["A team", "B team"],
      'The size can be either the "big one" or a "small one".' => ["big one", "small one"]
    }.each do |sentence, choices|
      assert_equal choices, NLtoYAML::Definitions.new("- #{sentence}\n").schema.settings.first.choices, sentence
    end

    size = NLtoYAML::Definitions.new(%(- The size can be small or large.\n- An "A size" means small.\n)).schema["size"]
    assert_equal({ "small" => "small", "large" => "large", "a size" => "small" }, size.values)
  end

  def test_an_owner_in_the_plural_keeps_its_s
    {
      ["The boss' office can be big or small.", "A boss's desk can be wide or narrow."] => %w[desk office],
      ["The boxes' lid can be flat or round.", "A box's size can be small or large."] => %w[lid size],
      ["The dragons' tongue can be forked or normal.", "A dragon's tail can be long or short."] => %w[tail tongue],
      ["The shape can be a glass or a box.", "The glasses' rim can be thick or thin."] => %w[glass.rim shape]
    }.each do |sentences, keys|
      [sentences, sentences.reverse].each do |lines|
        definitions = NLtoYAML::Definitions.new(lines.map { "- #{_1}\n" }.join)
        assert_empty definitions.problems, lines.join(" ")
        assert_equal keys, definitions.schema.settings.map(&:key).sort, lines.join(" ")
      end
    end

    other = NLtoYAML::Definitions.new(<<~MD)
      - The leaves' veins can be thick or thin.
      - A branch's twig can be long or short.
    MD
    assert_equal [%(don't know what "branch" is: the settings are about a leaf)], other.problems.map(&:message)
  end

  def test_a_part_named_in_the_other_number_is_the_same_setting
    {
      ["A tree's leaves can be green or red.", "A tree's leaf can also be yellow."] =>
        { "leaves" => %w[green red yellow] },
      ["The animal can be a dragon or a zebra.", "A dragon can have a forked tongue or a normal tongue.",
       "A dragon's tongues can also be long."] =>
        { "animal" => %w[dragon zebra], "dragon.tongue" => %w[forked normal long] },
      ["A room can have one bed or two beds.", "A room can also have three beds."] => { "bed" => %w[one two three] }
    }.each do |sentences, settings|
      schema = NLtoYAML::Definitions.new(sentences.map { "- #{_1}\n" }.join).schema
      assert_equal(settings, schema.settings.to_h { [_1.key, _1.choices] })
    end

    owned = NLtoYAML::Definitions.new(<<~MD)
      - A pizza's crust can be thin or thick.
      - A pizza can also have a stuffed crust.
    MD
    assert_equal [[], %w[thin thick stuffed]], [owned.problems, owned.schema["crust"].choices]
    one = NLtoYAML::Definitions.new("- A pizza can have a thin crust.\n- A pizza can also have a thick crust.\n")
    assert_equal [[], %w[thin thick]], [one.problems, one.schema["crust"].choices]

    twice = NLtoYAML::Definitions.new("- A tree's leaves can be green or red.\n- A tree's leaf can be big or small.\n")
    assert_match(/\Aleaves already has values \(green or red\)/, twice.problems.first.message)
  end

  def test_a_default_said_another_way_is_reported_not_read_as_a_value
    ["The size can be small or large (default: small).",
     "The size can be small or large, small by default."].each do |sentence|
      message = NLtoYAML::Definitions.new("- #{sentence}\n").problems.first.message
      assert_includes message, %(isn't read as a value. For a default, write "(by default)" right after its value)
    end
    schema = NLtoYAML::Definitions.new("- The theme can be default or dark.\n").schema
    assert_equal %w[default dark], schema["theme"].choices
  end

  def test_a_default_is_a_list_once_the_setting_takes_several_values
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The state can be bare (by default) or leafy.
      - The state can also be any of mossy.
    MD
    assert_equal ["bare"], schema["state"].default
  end

  def test_the_words_for_several_values
    ["can be several of", "can be some of", "can be many of", "can be one or several of", "can be any of:",
     "can be several:", "are several of", "are one or more of", "are any number of", "are also some of",
     "can be any combination of", "are any combination of", "can be more than one of", "are more than one of",
     "can be any combination of:", "can be at least one of", "are at least one of", "can be more than one:",
     "can be multiple:", "can be at least one:"].each do |words|
      sizes = NLtoYAML::Definitions.new("- The sizes #{words} 10, 20 or 30.\n").schema["sizes"]
      assert_equal [%w[10 20 30], true], [sizes.choices, sizes.many?], words
    end
  end

  def test_a_word_for_several_can_be_a_value_itself
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The count can be many or few.
      - The copies can be several, two or one.
      - The retention can be more than one year or less than one year.
      - The layout can be multiple columns or at least one column.
    MD
    assert_equal [%w[many few], %w[several two one], ["more than one year", "less than one year"],
                  ["multiple columns", "at least one column"]], schema.settings.map(&:choices)
    assert schema.settings.none?(&:many?)
  end

  def test_a_value_keeps_the_colon_inside_it
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The ratio can be 16:9 (by default) or 4:3, and the start can be 9:00 or 10:30.
      - The homepage can be https://a.example or https://b.example.
      - A page can have several parts: header, body or footer.
    MD
    assert_equal [%w[16:9 4:3], %w[9:00 10:30], %w[https://a.example https://b.example], %w[header body footer]],
                 schema.settings.map(&:choices)
    assert_equal "16:9", schema["ratio"].default
  end
end
