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
end
