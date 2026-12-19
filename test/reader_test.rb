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
                 asked: [%(I don't know "teal" as a theme colour. Which one did you mean?)]
    assert_reads website, "I want a light theme.", {}, "leave it out",
                 asked: [%(I don't know "light" as a theme colour. Which one did you mean?)]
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
    assert_reads newsletter, 'The sender name is "Le Petit Journal" and every subject should start with "[LPJ]".',
                 { "sender_name" => "Le Petit Journal", "subject_prefix" => "[LPJ]" }, 1, "subject prefix",
                 asked: ["Which sender name did you mean?", %(What is "[LPJ]"?)]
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
      assert_equal %(I don't know "#{word}" as a theme colour. Which one did you mean?), prompts.first, sentence
    end
    result, prompts = read(website, "The colour of the theme should be gren.", 1)
    assert_equal({ "theme_colour" => "green" }, result.settings)
    assert_equal [%(I don't know "gren" as a theme colour. Which one did you mean?)], prompts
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
end
