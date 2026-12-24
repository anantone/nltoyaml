require_relative "test_helper"

class ReaderTest < Minitest::Test
  include ReaderHelpers

  def test_clear_sentences_need_no_questions
    assert_reads website, 'I want a website that uses ERB for templating, the theme should be "light green" ' \
                          'and the title is "Not on my watch".',
                 { "theme_colour" => "green", "template_engine" => "ERB", "title" => "Not on my watch" },
                 asked: [], notes: { "theme_colour" => "light green" }
    assert_reads website, "Use Serbea with a green theme.",
                 { "theme_colour" => "green", "template_engine" => "Serbea" }, asked: []
    assert_reads website, "Use embedded ruby templates.", { "template_engine" => "ERB" }, asked: []
    assert_reads website, "Use navy blue.", { "theme_colour" => "blue" }, asked: [],
                                                                          notes: { "theme_colour" => "navy blue" }
    assert_reads website, 'The title is "X", yes "X".', { "title" => "X" }, asked: []
    assert_reads website, 'Use "ERB" templates and the title is "Leaf".',
                 { "template_engine" => "ERB", "title" => "Leaf" }, asked: []
    assert_reads website, 'I want a green theme and the title is "Blue".',
                 { "theme_colour" => "green", "title" => "Blue" }, asked: []
    assert_reads website, "I love green.", { "theme_colour" => "green" }, asked: []
  end

  def test_unrelated_sentences_are_skipped
    result, prompts = read(website, "Hello there.")
    assert result.skipped
    assert result.ok?
    assert_empty prompts
  end

  def test_two_values_for_one_setting_asks_which
    assert_reads website, "The theme is green or blue.", { "theme_colour" => "blue" }, "blue",
                 asked: ["Which theme colour did you mean?"]
    assert_reads website, 'The title is "A" or "B".', { "title" => "B" }, 2, asked: ["Which title did you mean?"]
  end

  def test_unknown_value_asks_and_can_be_left_out
    assert_reads website, 'Use ERB, the theme should be teal and the title is "X".',
                 { "theme_colour" => "green", "template_engine" => "ERB", "title" => "X" }, "green",
                 asked: [%(I don't know "teal". Which theme colour did you mean?)]
    assert_reads website, "I want a light theme.", {}, "leave it out",
                 asked: [%(I don't know "light". Which theme colour did you mean?)]
  end

  def test_typos_offer_the_close_values_first
    result, = read(website, "The theme should be gren.", "green")
    assert_equal({ "theme_colour" => "green" }, result.settings)
    asker = ScriptedAsker.new(["another theme colour", "red"])
    result = NLtoYAML::Reader.new(website, asker).read("The theme should be gren.")
    assert_equal ["green", "another theme colour", "leave it out"], asker.asked.first[1]
    assert_equal({ "theme_colour" => "red" }, result.settings)
    assert_reads website, "The template engine is liqiud.", { "template_engine" => "Liquid" }, "Liquid"
  end

  def test_title_without_quotes_offers_a_guess
    assert_reads website, "The title is Hello World.", { "title" => "Hello World" }, 1,
                 asked: [%(The title has no quotes. Did you mean "Hello World"?)]
    assert_reads website, "The title is Not on my watch.", { "title" => "Not on my watch" }, 1
    assert_reads website, "The title is Hello World.", { "title" => "Typed" }, "type it", "Typed"
    assert_reads website, "The title is 'Leaf'.", { "title" => "Leaf" }, 1,
                 asked: [%(The title has no quotes. Did you mean "Leaf"?)]
  end

  def test_quoted_text_with_no_setting_asks_what_it_is
    result = assert_reads website, 'I want a green theme for "Leaf".', { "theme_colour" => "green", "title" => "Leaf" },
                          "title", asked: [%(What is "Leaf"?)]
    assert_empty result.ignored
    assert_reads website, 'Use "ERB".', { "template_engine" => "ERB" }, "template engine: ERB"
    result = assert_reads website, 'Use "ERB".', {}, "ignore it"
    assert_equal ["ERB"], result.ignored
  end

  def test_negations_drop_values_instead_of_rejecting
    assert_reads website, "Use Liquid rather than ERB.", { "template_engine" => "Liquid" }, asked: []
    assert_reads website, "Use ERB but not a red theme.", { "template_engine" => "ERB" }, "leave it out",
                 asked: ["You said not red. Which theme colour then?"]
    assert_reads website, "I don't want a red theme.", { "theme_colour" => "green" }, "green"
    asker = ScriptedAsker.new(["leave it out"])
    NLtoYAML::Reader.new(website, asker).read("Don't use red.")
    refute_includes asker.asked.first[1], "red"
  end

  def test_a_negative_stops_where_a_new_clause_starts
    assert_reads website, "I don't like red and I want blue.", { "theme_colour" => "blue" }, asked: []
    assert_reads website, "Don't use red and use blue instead.", { "theme_colour" => "blue" }, asked: []
    assert_reads website, "Don't use red and blue.", {}, "leave it out",
                 asked: ["You said not red or blue. Which theme colour then?"]
  end

  def test_quotes_placed_before_their_names
    assert_reads newsletter, '"[LPJ]" is the prefix and "Le Petit Journal" the sender name.',
                 { "sender_name" => "Le Petit Journal", "subject_prefix" => "[LPJ]" }, asked: []
    assert_reads newsletter, 'The sender name is "Le Petit Journal" and the prefix is "[LPJ]".',
                 { "sender_name" => "Le Petit Journal", "subject_prefix" => "[LPJ]" }, asked: []
  end

  def test_one_quote_for_two_named_settings_asks
    sentence = 'The sender name and the prefix are "X".'
    which = %("X" is for which setting?)
    assert_reads newsletter, sentence, { "sender_name" => "X", "subject_prefix" => "X" }, "both", asked: [which]
    assert_reads newsletter, sentence, { "sender_name" => "X" }, "sender name", "leave it out",
                 asked: [which, "What should the subject prefix be?"]
  end

  def test_quote_for_a_setting_that_was_not_named
    assert_reads newsletter, 'The sender name is "Le Petit Journal" and every issue starts with "[LPJ]".',
                 { "sender_name" => "Le Petit Journal", "subject_prefix" => "[LPJ]" }, 1, "subject prefix",
                 asked: ["Which sender name did you mean?", %(What is "[LPJ]"?)]
  end

  def test_a_word_of_a_name_names_a_text_setting_for_a_quote_left_over
    both = { "sender_name" => "Le Petit Journal", "subject_prefix" => "[LPJ]" }
    assert_reads newsletter, 'The sender name is "Le Petit Journal" and every subject should start with "[LPJ]".',
                 both, asked: []
    assert_reads newsletter, 'The sender is "Le Petit Journal", the subject "[LPJ]".', both, asked: []
    assert_reads newsletter, 'The subject is "[LPJ]".', { "subject_prefix" => "[LPJ]" }, asked: []
  end

  def test_a_name_in_the_same_clause_is_nearer_than_one_across
    both = { "sender_name" => "Le Petit Journal", "subject_prefix" => "[LPJ]" }
    assert_reads newsletter, 'Subjects start with "[LPJ]" and the sender name is "Le Petit Journal".', both, asked: []
    assert_reads newsletter, 'The prefix for every subject we send is "[LPJ]" and the sender name is "LPJ".',
                 { "sender_name" => "LPJ", "subject_prefix" => "[LPJ]" }, asked: []
  end

  def test_a_word_of_a_name_is_not_needed_when_the_quotes_are_placed
    assert_reads newsletter, 'The sender name is "A" for every subject.', { "sender_name" => "A" }, asked: []
    assert_reads newsletter, 'The subject prefix is "[LPJ]" and the subject is short.',
                 { "subject_prefix" => "[LPJ]" }, asked: []
  end

  def test_shared_values_go_to_the_nearest_setting_or_ask
    assert_reads colours, "The background colour is white and the text colour is black.",
                 { "background_colour" => "white", "text_colour" => "black" }, asked: []
    assert_reads colours, "The text colour is navy, the background colour is grey.",
                 { "background_colour" => "grey", "text_colour" => "navy" }, asked: []
    assert_reads colours, "Use white.", { "background_colour" => "white", "text_colour" => "white" }, "both",
                 asked: [%("white" is for which setting?)]
  end

  def test_the_unknown_word_is_where_the_value_sits
    {
      "The colour of the theme should be like grass." => "grass",
      "The colour of the theme should be teal." => "teal",
      "The theme colour of the site should be teal." => "teal",
      "I would like the theme to be teal." => "teal",
      "The theme must be teal." => "teal",
      "Theme colour: teal." => "teal",
      "Could we go with a greenish theme?" => "greenish"
    }.each do |sentence, word|
      _, prompts = read(website, sentence)
      assert_equal %(I don't know "#{word}". Which theme colour did you mean?), prompts.first, sentence
    end
    result, prompts = read(website, "The colour of the theme should be gren.", 1)
    assert_equal({ "theme_colour" => "green" }, result.settings)
    assert_equal [%(I don't know "gren". Which theme colour did you mean?)], prompts
  end

  def test_unanswered_questions_become_problems
    result, = read(website, "The theme is green or blue.")
    refute result.ok?
    assert_equal ["Which theme colour did you mean?"], result.problems.map(&:prompt)
    assert_equal %w[green blue], result.problems.first.choices
    result = NLtoYAML::Reader.new(website).read('Use "ERB".')
    assert_equal [%(What is "ERB"?)], result.problems.map(&:prompt)
    assert_equal ["template engine: ERB", "title", "ignore it"], result.problems.first.choices
    result, = read(website, "The title is Hello World.", "type it")
    assert_equal [NLtoYAML::Reader::Question.new("Type the title:", nil)], result.problems
  end

  def test_a_value_can_be_a_negation_word
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The border can be none, thin or thick.
      - The newsletter can be yes or no.
      - The cache can be always or never.
    MD
    assert_reads schema, "The border should be none.", { "border" => "none" }, asked: []
    assert_reads schema, "Newsletter: no.", { "newsletter" => "no" }, asked: []
    assert_reads schema, "No newsletter, thanks.", { "newsletter" => "no" }, asked: []
    assert_reads schema, "The cache is never.", { "cache" => "never" }, asked: []
    assert_reads schema, "Not yes for the newsletter.", { "newsletter" => "no" }, asked: []
    assert_reads schema, "The border should not be none.", { "border" => "thin" }, "thin",
                 asked: ["You said not none. Which border then?"]
  end

  def test_a_value_can_be_turned_down_after_it_is_named
    assert_reads website, "Red isn't right, use blue.", { "theme_colour" => "blue" }, asked: []
    assert_reads website, "Red is not what I want.", { "theme_colour" => "green" }, "green",
                 asked: ["You said not red. Which theme colour then?"]
    assert_reads website, "Anything but red.", { "theme_colour" => "blue" }, "blue",
                 asked: ["You said not red. Which theme colour then?"]
    assert_reads website, "The theme is green, isn't it?", { "theme_colour" => "green" }, asked: []
    assert_reads website, "Make it green if it isn't already.", { "theme_colour" => "green" }, asked: []
  end

  def test_a_value_is_turned_down_by_a_verb_written_in_full
    ["Red does not work.", "Red did not work.", "Red will not do.", "Red cannot be used.", "Red can not be used.",
     "Red will never do.", "Red can no longer be used."].each do |sentence|
      assert_reads website, sentence, { "theme_colour" => "green" }, "green",
                   asked: ["You said not red. Which theme colour then?"]
    end
    assert_reads website, "Red cannot be used, so blue.", { "theme_colour" => "blue" }, asked: []
    # "Do not" gives an order more often than it follows a value, and "would not" isn't a no.
    assert_reads website, "I want red do not be late.", { "theme_colour" => "red" }, asked: []
    assert_reads website, "Red would not be bad.", { "theme_colour" => "red" }, asked: []
  end

  def test_a_verb_in_full_is_not_read_next_to_another_value_of_the_setting
    # After two values joined by "and" or "or", which one is meant is asked.
    assert_reads newsletter, "Monday or Tuesday will not work.", { "send_day" => "Monday" }, "Monday",
                 asked: ["Which send day did you mean?"]
    assert_reads newsletter, "Monday, Tuesday and Friday cannot be used.", { "send_day" => "Friday" }, "Friday",
                 asked: ["Which send day did you mean?"]
    # With another value after the verb, the "not" is about that one.
    assert_reads website, "Red cannot replace blue.", { "theme_colour" => "red" }, asked: []
    assert_reads website, "I want red cannot stand blue", { "theme_colour" => "red" }, asked: []
    # A value across a comma, or of another setting, isn't next to it.
    assert_reads website, "I want red, blue will not do.", { "theme_colour" => "red" }, asked: []
    assert_reads newsletter, "A weekly newsletter, and Monday does not work.",
                 { "frequency" => "weekly", "send_day" => "Sunday" }, "Sunday",
                 asked: ["You said not Monday. Which send day then?"]
  end

  def test_a_verb_with_a_capital_letter_starts_a_new_line
    # The lines of a paragraph are read as one sentence.
    request = NLtoYAML::Request.new(website).read("The theme should be red\nDon't use ERB or Serbea\n")
    assert_empty request.problems
    assert_equal({ "theme_colour" => "red", "template_engine" => "Liquid" }, request.values)
    assert_reads website, "I want Liquid Cannot stand ERB", { "template_engine" => "Liquid" }, asked: []
    assert_reads website, "RED ISN'T RIGHT.", { "theme_colour" => "green" }, "green",
                 asked: ["You said not red. Which theme colour then?"]
  end

  def test_filler_words_are_not_shades
    assert_reads website, "Not red but blue.", { "theme_colour" => "blue" }, asked: []
    assert_reads website, "I want my theme very light green.", { "theme_colour" => "green" },
                 asked: [], notes: { "theme_colour" => "light green" }
  end

  def test_names_in_the_plural_and_the_singular
    tree = NLtoYAML.load(File.join(EXAMPLES, "tree/definitions.md"))
    assert_reads tree, "A red leaf.", { "leaves" => "red" }, asked: []
    assert_reads tree, "Please leave the tree leafless.", { "state" => "leafless" }, asked: []
    asker = ScriptedAsker.new(["other leaves", "red"])
    NLtoYAML::Reader.new(tree, asker).read("Leaves: gren.")
    assert_equal [[%(I don't know "gren". Which leaves did you mean?), ["green", "other leaves", "leave it out"]],
                  ["Which leaves then?", ["orange", "red", "leave it out"]]], asker.asked

    news = NLtoYAML::Definitions.new("- The news can be on or off.\n- The theme can be dark or light.\n").schema
    assert_reads news, "I want a new dark theme.", { "theme" => "dark" }, asked: []
    assert_reads news, "The news is on.", { "news" => "on" }, asked: []
  end

  def test_case_is_folded_as_it_is_matched
    schema = NLtoYAML::Definitions.new("- The street can be Hauptstraße or Ring.\n").schema
    assert_reads schema, "The street is HAUPTSTRASSE.", { "street" => "Hauptstraße" }, asked: []
  end

  def test_each_quote_goes_to_the_name_it_is_linked_to
    both = { "sender_name" => "A", "subject_prefix" => "B" }
    ['The sender name is "A", the subject prefix "B".', 'The sender name is "A"; the subject prefix is "B".',
     'Sender name: "A", subject prefix: "B".', 'The sender name should be "A", and "B" the subject prefix.',
     '"A" is the sender name, the subject prefix is "B".'].each do |sentence|
      assert_reads newsletter, sentence, both, asked: []
    end
    assert_reads newsletter, 'The sender name is "A", the subject prefix "B", and "C".',
                 { "sender_name" => "A", "subject_prefix" => "C" }, 2, asked: ["Which subject prefix did you mean?"]
    assert_reads newsletter, 'The sender name and the subject prefix: "Le Petit Journal" then "[LPJ]".',
                 { "sender_name" => "Le Petit Journal", "subject_prefix" => "[LPJ]" }, "sender name",
                 asked: [%("Le Petit Journal" is for which setting?)]
  end

  def test_a_name_alone_or_a_quoted_value_turned_down_asks
    assert_reads website, "The theme.", { "theme_colour" => "red" }, "red", asked: ["Which theme colour did you mean?"]
    assert_reads website, 'The template engine is not "ERB".', { "template_engine" => "Liquid" }, "Liquid",
                 asked: ["You said not ERB. Which template engine then?"]
    assert_reads website, 'Not "ERB".', { "template_engine" => "Liquid" }, "Liquid",
                 asked: ["You said not ERB. Which template engine then?"]
  end

  def test_a_value_of_more_than_three_settings_asks_for_one
    names = %w[background text border shadow]
    four = NLtoYAML::Definitions.new(names.map { "- The #{_1} can be white or black.\n" }.join).schema
    asker = ScriptedAsker.new(["border"])
    result = NLtoYAML::Reader.new(four, asker).read("Use white.")
    assert_equal [[%("white" is for which setting?), %w[background text border shadow]]], asker.asked
    assert_equal({ "border" => "white" }, result.settings)
  end

  def test_plurals_in_ies_and_es
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The categories can be any of news or sports.
      - The boxes can be any of small or large.
    MD
    assert_reads schema, "The category is sporst.", { "categories" => ["sports"] }, "sports",
                 asked: [%(I don't know "sporst". Which categories did you mean?)]
    assert_reads schema, "One box is larg.", { "boxes" => ["large"] }, "large",
                 asked: [%(I don't know "larg". Which boxes did you mean?)]
  end

  def test_the_words_of_a_text_without_quotes_are_not_read_as_other_settings
    assert_reads website, "The title is Green Days.", { "title" => "Green Days" }, %("Green Days"),
                 asked: [%(The title has no quotes. Did you mean "Green Days"?)]
    assert_reads website, "The title is My Theme.", { "title" => "My Theme" }, %("My Theme"),
                 asked: [%(The title has no quotes. Did you mean "My Theme"?)]
    assert_reads website, "The title is Green Days and the theme is red.",
                 { "theme_colour" => "red", "title" => "Green Days" }, %("Green Days")
    assert_reads colours, "The title is White Nights.", { "title" => "White Nights!" }, "type it", "White Nights!",
                 asked: [%(The title has no quotes. Did you mean "White Nights"?), "Type the title:"]
    assert_reads newsletter, "The sender name is Subject Prefix Fans.", { "sender_name" => "Subject Prefix Fans" },
                 %("Subject Prefix Fans")
  end

  def test_a_text_left_out_leaves_its_words_to_the_other_settings
    assert_reads website, "Change the title colour to green.", { "theme_colour" => "green" }, "leave it out",
                 asked: [%(The title has no quotes. Did you mean "colour to green"?)]
    assert_reads colours, "The title is White Nights.", { "text_colour" => "white" }, "leave it out", "text colour",
                 asked: [%(The title has no quotes. Did you mean "White Nights"?), %("White" is for which setting?)]
    result, = read(website, "The title is Green Days.")
    assert_empty result.settings
    assert_equal [%(The title has no quotes. Did you mean "Green Days"?)], result.problems.map(&:prompt)
  end

  def test_an_unknown_word_is_shown_without_its_marks
    ["The theme is 'gren'.", "The theme is ‘gren’.", "Theme colour — gren"].each do |sentence|
      assert_reads website, sentence, { "theme_colour" => "green" }, "green",
                   asked: [%(I don't know "gren". Which theme colour did you mean?)]
    end
    assert_reads website, "The theme: -", { "theme_colour" => "red" }, "red",
                 asked: ["Which theme colour did you mean?"]
  end

  def test_a_word_with_accents_is_one_word
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The newsletter can be on or off.
      - The frequency can be daily, weekly or monthly.
      - The format can be rich or plain.
      - The café can be open or closed.
    MD
    assert_reads schema, "Send the Noël edition weekly.", { "frequency" => "weekly" }, asked: []
    assert_reads schema, "Ask the garçon for the weekly edition.", { "frequency" => "weekly" }, asked: []
    assert read(schema, "We are based in Zürich.").first.skipped
    assert_reads schema, "The cafés are open.", { "café" => "open" }, asked: []
  end

  def test_a_negation_inside_a_hyphenated_word_is_not_one
    assert_reads website, "I want a no-nonsense green theme.", { "theme_colour" => "green" },
                 asked: [], notes: { "theme_colour" => "no-nonsense green" }
    assert_reads website, "A not-so-dark green theme.", { "theme_colour" => "green" }, asked: []
    assert_reads newsletter, "Send it from no-reply@example.com weekly.", { "frequency" => "weekly" }, asked: []
    assert_reads newsletter, "A never-ending weekly newsletter.", { "frequency" => "weekly" }, asked: []
  end

  def test_a_negation_inside_a_name_is_not_one
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The do not disturb mode can be on or off.
      - The no smoking area can be the terrace, the garden or the roof.
      - The theme can be green, red or blue.
    MD
    assert_reads schema, "The do not disturb mode is on.", { "do_not_disturb_mode" => "on" }, asked: []
    assert_reads schema, "A green theme, and the do not disturb mode is off.",
                 { "do_not_disturb_mode" => "off", "theme" => "green" }, asked: []
    assert_reads schema, "The no smoking area is the terrace, not the roof.", { "no_smoking_area" => "terrace" },
                 asked: []
    assert_reads schema, "The do not disturb mode is not on.", { "do_not_disturb_mode" => "off" }, asked: []
    assert_reads schema, "Turn on do not disturb mode.", { "do_not_disturb_mode" => "on" }, asked: []
  end

  def test_the_not_of_a_name_is_not_the_verb_of_the_value_before_it
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The can't miss banner can be big or small.
      - The will not fix label can be red or grey.
    MD
    assert_reads schema, "A big can't miss banner.", { "can_t_miss_banner" => "big" }, asked: []
    assert_reads schema, "A red will not fix label.", { "will_not_fix_label" => "red" }, asked: []
    assert_reads schema, "Big can't be right for the can't miss banner.", { "can_t_miss_banner" => "small" }, asked: []
  end

  def test_any_kind_of_space_goes_between_words
    tree = NLtoYAML.load(File.join(EXAMPLES, "tree/definitions.md"))
    assert_reads tree, "A tree with\u00A0leaves.", { "state" => "with leaves" }, asked: []
    assert_reads website, "The theme\u00A0colour\u2009is\u202Fgreen.", { "theme_colour" => "green" }, asked: []
    assert_reads website, "The title\u00A0is\u00A0“Dix\u00A0ans”.", { "title" => "Dix\u00A0ans" }, asked: []
  end

  def test_a_list_and_its_questions_follow_the_order_of_the_sentence
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The starters can be any of soup, salad or bread.
      - The sides can be any of salad, rice or bread.
    MD
    assert_reads schema, "The sides are rice and bread.", { "sides" => %w[rice bread] }, asked: []
    assert_reads schema, "Rice, then bread.", { "sides" => %w[rice bread] }, "sides",
                 asked: [%("bread" is for which setting?)]
  end

  def test_a_text_without_quotes_keeps_its_periods
    assert_reads office, "The contact email is hello@example.com.", { "contact_email" => "hello@example.com" }, 1,
                 asked: [%(The contact email has no quotes. Did you mean "hello@example.com"?)]
    assert_reads office, "The version is 1.2.", { "version" => "1.2" }, 1
    assert_reads office, "The homepage is https://example.com/blue.", { "homepage" => "https://example.com/blue" }, 1
    assert_reads office, "The title is Mr. Fox.", { "title" => "Mr. Fox" }, 1
    assert_reads office, "The title is 1,000 Days, the theme is red.",
                 { "theme_colour" => "red", "title" => "1,000 Days" }, 1
    assert_reads office, 'The title is "Leaf.', { "title" => "Leaf" }, 1,
                 asked: [%(The title has no quotes. Did you mean "Leaf"?)]
  end

  def test_values_and_names_inside_an_address_are_not_read
    assert read(office, "See https://example.com/red for what I mean.").first.skipped
    assert read(office, "Write to red.fox@example.com about the www.example.com/border page.").first.skipped
    assert_reads office, "The theme is red, as on www.example.com/blue.", { "theme_colour" => "red" }, asked: []
    senders = NLtoYAML::Definitions.new("- The sender can be news@example.com or info@example.com.\n").schema
    assert_reads senders, "Send it from info@example.com.", { "sender" => "info@example.com" }, asked: []
  end

  def test_a_negation_stops_at_a_clause_about_another_setting
    assert_reads office, "I don't want a red theme and the border should be thin.",
                 { "theme_colour" => "green", "border" => "thin" }, "green",
                 asked: ["You said not red. Which theme colour then?"]
    assert_reads office, "The theme isn't red and the border is thin.",
                 { "theme_colour" => "blue", "border" => "thin" }, "blue"
    assert_reads office, 'Not red and the title is "Leaf".', { "theme_colour" => "blue", "title" => "Leaf" }, "blue"
    assert_reads office, "I don't want a red theme or a thick border.",
                 { "theme_colour" => "green", "border" => "thin" }, "green", "thin",
                 asked: ["You said not red. Which theme colour then?", "You said not thick. Which border then?"]
  end

  def test_a_negation_right_before_a_name_covers_only_that_name
    assert_reads office, "No border and a green theme.", { "theme_colour" => "green", "border" => "none" }, "none",
                 asked: ["Which border did you mean?"]
    assert_reads office, "Without a border and with a green theme.", { "theme_colour" => "green" }, "leave it out"
  end

  def test_a_word_like_no_is_a_value_only_of_a_setting_that_is_named
    assert_reads office, "No newsletter, thanks.", { "newsletter" => "no" }, asked: []
    assert_reads office, "No red theme, please.", { "theme_colour" => "blue" }, "blue",
                 asked: ["You said not red. Which theme colour then?"]
    assert read(office, "None of that.").first.settings.empty?
  end

  def test_a_filler_word_is_a_value_where_something_marks_it_as_one
    assert_reads marked, "Send it on Sunday.", { "send_day" => "Sunday" }, asked: []
    assert read(marked, "Turn it on.").first.skipped
    # The sentence names its setting.
    assert_reads marked, "Turn the tracking on.", { "tracking" => "on" }, asked: []
    assert_reads marked, "Switch on tracking.", { "tracking" => "on" }, asked: []
    # It gives another value of the setting, and asks which, as with any two values.
    assert_reads marked, "It's off now, turn it on.", { "tracking" => "on" }, "on",
                 asked: ["Which tracking did you mean?"]
    assert_reads marked, "Turn it off on Friday.", { "tracking" => "off", "send_day" => "Friday" }, "off",
                 asked: ["Which tracking did you mean?"]
    # It's all there is.
    assert_reads marked, "On.", { "tracking" => "on" }, asked: []
    truth = NLtoYAML::Definitions.new("- The tracking can be true or false.\n- On means true.\n").schema
    assert read(truth, "Send it on Sunday.").first.skipped
    assert_reads truth, "The tracking is on.", { "tracking" => "true" }, asked: []
  end

  def test_a_filler_word_stands_out_by_its_capitals
    assert_reads marked, "We are based in the US.", { "country" => "US" }, asked: []
    assert_reads marked, "US customers only.", { "country" => "US" }, asked: []
    assert read(marked, "Tell us more about it.").first.skipped
    assert_reads marked, "We start in May.", { "start_month" => "May" }, asked: []
    # The capital of a first word is any word's, and a single letter is no mark.
    assert read(marked, "May we start soon?").first.skipped
    assert read(marked, "We may start soon.").first.skipped
    assert read(marked, "A big change, please.").first.skipped
    # With the name of the setting, it's read however it's written.
    assert_reads marked, "The country is us.", { "country" => "US" }, asked: []
    assert_reads marked, "The start month is may.", { "start_month" => "May" }, asked: []
    assert_reads marked, "The grade is A.", { "grade" => "A" }, asked: []
  end

  def test_a_filler_word_with_a_capital_in_the_definitions_is_read_like_any_other
    toggle = NLtoYAML::Definitions.new("- The tracking can be On or Off.\n- The day can be Friday or Sunday.\n").schema
    assert_reads toggle, "Turn the tracking on.", { "tracking" => "On" }, asked: []
    assert_reads toggle, "on", { "tracking" => "On" }, asked: []
    assert_reads toggle, "Send it on Sunday.", { "day" => "Sunday" }, asked: []
    assert_reads toggle, "It was off, turn it on.", { "tracking" => "On" }, "On",
                 asked: ["Which tracking did you mean?"]
    codes = NLtoYAML::Definitions.new("- The country can be France or Italy.\n- IT means Italy.\n").schema
    assert_reads codes, "Our office is in IT.", { "country" => "Italy" }, asked: []
    assert read(codes, "Make it nice.").first.skipped
    # Another word for a value isn't kept as it's defined: inside the sentence, any capital does.
    months = NLtoYAML::Definitions.new("- The start month can be 4, 5 or 6.\n- May means 5.\n").schema
    assert_reads months, "We start in May.", { "start_month" => "5" }, asked: []
    assert read(months, "We may start soon.").first.skipped
    assert read(months, "May we start soon?").first.skipped
  end

  def test_a_filler_word_of_a_settings_file_is_such_a_word_too
    values = { "um" => "um", "fast" => "fast" }
    pace = NLtoYAML::Setting.new(key: "pace", phrase: "pace", names: ["pace"], values:)
    schema = NLtoYAML::Schema.new([pace], filler: NLtoYAML::FILLER + ["um"])
    assert read(schema, "Um, make it nice.").first.skipped
    assert_reads schema, "The pace is um.", { "pace" => "um" }, asked: []
  end

  def test_a_number_like_1_5_or_16_9_is_one_word
    assert_reads numbers, "The line height is 1.5.", { "line_height" => "1.5" }, asked: []
    assert_reads numbers, "The python version is 3.10.", { "python_version" => "3.10" }, asked: []
    assert_reads numbers, "A 1.5 line height, 2 columns.", { "columns" => "2", "line_height" => "1.5" }, asked: []
    assert_reads numbers, "A 4:3 ratio with 3 columns.", { "columns" => "3", "ratio" => "4:3" }, asked: []
    assert_reads numbers, "Start at 9:00, 5 columns, line height 2.",
                 { "columns" => "5", "line_height" => "2", "start" => "9:00" }, asked: []
  end

  def test_a_number_that_is_not_a_value_is_asked_about_whole
    assert_reads numbers, "The margin is 10.5.", { "margin" => "10" }, "10",
                 asked: [%(I don't know "10.5". Which margin did you mean?)]
    assert_reads numbers, "Columns: 3.5", { "columns" => "3" }, "3",
                 asked: [%(I don't know "3.5". Which columns did you mean?)]
    assert_reads numbers, "The ratio is 16:10.", { "ratio" => "16:9" }, "16:9",
                 asked: [%(I don't know "16:10". Which ratio did you mean?)]
    assert_reads numbers, "Start at 9:15.", { "start" => "9:00" }, "9:00",
                 asked: [%(I don't know "9:15". Which start did you mean?)]
  end

  def test_a_value_inside_a_longer_value_of_another_setting_is_not_read
    assert_reads zebra, "The stripes are white on black.", { "stripes" => "white on black" }, asked: []
    assert_reads zebra, "White on black.", { "stripes" => "white on black" }, asked: []
    assert_reads zebra, "The theme is green and the stripes are white on black.",
                 { "theme" => "green", "stripes" => "white on black" }, asked: []
    assert_reads zebra, "I want black on white stripes and a black theme.",
                 { "theme" => "black", "stripes" => "black on white" }, asked: []
    assert_reads zebra, "A dark green mood.", { "mood" => "dark green" }, asked: []
    assert_reads zebra, "Not white on black.", { "stripes" => "black on white" }, asked: []
  end

  def test_the_shorter_value_is_read_when_only_its_setting_is_named
    assert_reads zebra, "The theme is dark green.", { "theme" => "green" }, asked: []
    assert_reads zebra, "The theme is white on black.", { "theme" => "white" }, "white",
                 asked: ["Which theme did you mean?"]
  end

  def test_a_value_inside_a_longer_name_is_not_read
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The format can be HTML or text.
      - The text colour can be navy or black.
      - The mode can be dark or light.
      - The dark mode can be on or off.
      - The plain text font can be plain or fancy.
    MD
    assert_reads schema, "The text colour is navy.", { "text_colour" => "navy" }, asked: []
    assert_reads schema, "A navy text colour, in HTML.", { "format" => "HTML", "text_colour" => "navy" }, asked: []
    assert_reads schema, "The text colour is black, as text.", { "format" => "text", "text_colour" => "black" },
                 asked: []
    assert_reads schema, "The dark mode is off and the mode is light.", { "mode" => "light", "dark_mode" => "off" },
                 asked: []
    assert_reads schema, "The plain text font is fancy.", { "plain_text_font" => "fancy" }, asked: []
  end

  def test_a_value_is_not_taken_for_the_name_of_another_setting
    schema = NLtoYAML::Definitions.new(<<~MD).schema
      - The mode can be depth or light.
      - The background light can be on or off.
      - The plan can be power or eco.
      - A unicorn's powers can be any of fire or air.
    MD
    assert_reads schema, "The mode is light.", { "mode" => "light" }, asked: []
    assert_reads schema, "The plan is power.", { "plan" => "power" }, asked: []
    assert_reads schema, "Light mode, the background light off, fire powers.",
                 { "mode" => "light", "background_light" => "off", "powers" => ["fire"] }, asked: []
  end

  def test_a_word_of_one_of_its_own_values_is_not_unknown
    assert_reads zebra, "The theme and the stripes: white on black.",
                 { "theme" => "green", "stripes" => "white on black" }, "green", asked: ["Which theme did you mean?"]
    assert_reads colours, "The background colour and the text colour are white.",
                 { "background_colour" => "grey", "text_colour" => "white" }, "grey",
                 asked: ["Which background colour did you mean?"]
  end

  def test_what_a_thing_has_is_read_with_or_without_the_word_for_it
    pizza = NLtoYAML::Definitions.new(<<~MD).schema
      - A pizza can have a thin crust or a thick crust.
      - A pizza can have a small size or a large size.
    MD
    assert_reads pizza, "The crust should be thick.", { "crust" => "thick" }, asked: []
    assert_reads pizza, "A large pizza with a thin crust.", { "crust" => "thin", "size" => "large" }, asked: []
    assert_reads pizza, "Thick and small, please.", { "crust" => "thick", "size" => "small" }, asked: []
    assert_reads pizza, "I'd like a pizza.", {}, asked: []
  end

  private

  def zebra
    @zebra ||= NLtoYAML::Definitions.new(<<~MD).schema
      - The theme can be black, white or green.
      - The stripes can be "white on black" or "black on white".
      - The mood can be dark green, light blue or calm.
    MD
  end

  def numbers
    @numbers ||= NLtoYAML::Definitions.new(<<~MD).schema
      - The columns can be 1, 2, 3, 4 or 5.
      - The line height can be 1.2, 1.5 or 2.
      - The python version can be 3.9, 3.10 or 3.11.
      - The margin can be 0, 10 or 20.
      - The ratio can be 16:9 or 4:3.
      - The start can be 9:00 or 10:30.
    MD
  end

  def marked
    @marked ||= NLtoYAML::Definitions.new(<<~MD).schema
      - The tracking can be on or off.
      - The send day can be Friday or Sunday.
      - The country can be FR, IT or US.
      - The start month can be April, May or June.
      - The grade can be A, B or C.
    MD
  end

  def office
    @office ||= NLtoYAML::Definitions.new(<<~MD).schema
      - The theme colour can be green, red or blue.
      - The theme colour is also called the theme.
      - The border can be none, thin or thick.
      - The newsletter can be yes or no.
      - The title can be any text in quotes.
      - The contact email can be any text in quotes.
      - The version can be any text in quotes.
      - The homepage can be any text in quotes.
    MD
  end
end
