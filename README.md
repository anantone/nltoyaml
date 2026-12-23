# NLtoYAML

Plain English settings in, YAML out.

You describe your settings once, in plain English sentences. Then anyone can write what they want
in a Markdown file, the way they would say it, and nltoyaml turns it into a YAML file. When a
sentence is unclear, it asks instead of guessing. It runs on plain rules: no AI model, no network.

You may define settings and collect requests from many people: see [Collecting requests from several people](#collecting-requests-from-several-people).

## Install

    gem install nltoyaml

Needs Ruby 3.3 or later.

## Quick start

**1. Describe your settings** in a Markdown file, say `definitions.md`:

    # Website settings

    - The theme colour can be green, red or blue.
    - The theme colour is also called the color or the theme.
    - Shades like light green are read as the plain theme colour.
    - The template engine can be ERB, Serbea or Liquid.
    - Embedded Ruby means ERB.
    - The title can be any text in quotes.

**2. Write what you want** in another Markdown file, say `request.md`:

    I want a light green theme and embedded Ruby templates.
    The title is "Leaf".

**3. Run nltoyaml** with both files:

    $ nltoyaml definitions.md request.md
    ok I want a light green theme and embedded Ruby templates.
       theme_colour: green
       template_engine: ERB
    ok The title is "Leaf".
       title: Leaf

    Here is what I understood:
      The theme colour will be green.
        !! you wrote "light green", read as plain green
      The template engine will be ERB.
      The title will be “Leaf”.
    Is this correct? [y/N] y
    Saved config.yml

`config.yml` now holds:

    ---
    theme_colour: green
    template_engine: ERB
    title: Leaf

To check how your definitions were understood before writing a request:

    $ nltoyaml check definitions.md
    Settings from definitions.md:
      theme_colour: green, red, blue (shades allowed)
        named by: theme colour, colour, color, theme
      template_engine: ERB (or embedded ruby), Serbea, Liquid
        named by: template engine, engine
      title: any text in quotes
        named by: title

## When a sentence is unclear

nltoyaml asks, with numbered choices. Type a number, or the choice itself:

    $ nltoyaml definitions.md typo.md
    ?? Use a gren theme with Liquid, not ERB.
       I don't know "gren". Which theme colour did you mean?
         1) green
         2) another theme colour
         3) leave it out
       > 1
    ok Use a gren theme with Liquid, not ERB.
       theme_colour: green
       template_engine: Liquid

Other questions you may get: which setting a quoted text is for, which value you meant when a
sentence gives two, and which value to keep when a later sentence changes an earlier one.

Where a choice starts with a number, the choices have letters instead (`a) 2`, `b) 3`), so that
a number you type is never taken for a place in the list.

To answer later, in a file, add `-n` (never ask) and `-a answers.yml`. Nothing is saved yet, and
the questions are written to `answers.yml` with their choices:

    The theme should be gren.:
      # Choices:
      #   1) green
      #   2) another theme colour
      #   3) leave it out
      I don't know "gren". Which theme colour did you mean?:

Write the answer after the colon (`green`, or its number `1`), then run the same command again.
Answers that may lead to a follow-up question are fine: the next run asks it, in the same file.

- An answer is read as it's written, up to the end of the line. It needs no quotes, even if it's
  `yes`, a date, or a text with a colon or a `#` in it.
- Where a choice is "type it", you can write the text itself as the answer.
- An answer that is none of the choices isn't used: the question stays open, and the file says
  so above it.
- Answers stay in the file and are replayed on every run, so you're never asked twice. Only the
  answers used in the last run are kept.
- When a later sentence changes a setting, the later value wins with `-n`. The file records that
  as an answer you can change (to `2` for the earlier value, or `b` if the values are numbers).
- Without `-a`, `-n` just lists the questions and exits with status 1.

## Collecting requests from several people

**1. Write and check the definitions** as in the quick start.

**2. Write a guide** for the people who'll write requests, and send it to them:

    nltoyaml guide definitions.md > guide.md

It lists each setting with its values and other names, plus an example request that nltoyaml
has checked it can read. The start of the guide for the quick start's definitions:

    # What you can ask for

    Write what you want in plain sentences, in a text or Markdown file. Mention only what you
    care about.

    For example:

        The theme colour is green.
        The template engine is ERB.
        The title is "My title".

    ## Theme colour

    - Choose from green, red or blue.
    - Shades like "dark green" are fine: they're read as plain green.
    - Other words for it: colour, color or theme.

**3. Collect the requests** in a folder, one Markdown file per person: `requests/alice.md`,
`requests/bob.md`. Keep only requests in it (the definitions file is skipped if it's there).

**4. Read the whole folder:**

    $ nltoyaml definitions.md requests
    ok alice.md: saved requests/alice.yml
    ?? bob.md: 3 question(s) waiting in requests/bob.answers.yml
    -- carol.md: nothing to set

    1 of 3 request(s) done.
    Answer the questions in the answers files, then run the same command again.
    A request with nothing to set names no setting: `nltoyaml guide` shows what can be set.

Nobody is asked anything during the run. Each request that's clear gets its YAML next to it
(`-o DIR` puts the YAML files in another folder). Each one with questions gets an answers file,
like the one above. A request that can't be read, or whose answers file can't, is marked `!!` with
the reason, and the others still go through.

**5. Get the questions answered**: send `bob.answers.yml` to Bob, or answer it yourself. Then run
the same command again. Finished requests are simply written again, and the command exits with
status 0 once every request is done.

## Writing definitions

One setting per idea, one sentence per line. List items and plain paragraphs both work.

| To say | Write |
|---|---|
| A setting and its values | The frequency can be daily, weekly or monthly. |
| | The format is one of HTML or text. / The language is either English or French. |
| A setting that takes any text | The title can be any text in quotes. |
| Other names for a setting | The theme colour is also called the color or the theme. |
| | Schedule and how often also mean the frequency. |
| Other words for a value | Embedded Ruby means ERB. / Plain text stands for text. |
| Read "light green" as plain green | Shades like light green are read as the plain theme colour. |
| A setting that takes several values | The toppings can be any of cheese, ham or olives. |
| A default value | By default, the frequency is weekly. / The format is HTML by default. |
| | A tree's state can be with leaves (by default) or leafless. |
| A setting of a setting | An animal's state is either living or dead. |
| A setting of the thing itself | A tree's leaves can be green, orange or red. |
| | A pizza can have several toppings: cheese, ham or olives. |
| | A pizza can have a thin crust or a thick crust. |
| A rule between settings | A leafless tree does not have leaves. / A bare tree has no leaves. |
| A setting that belongs to one choice | A dragon can have a forked tongue or a normal tongue. |
| | A unicorn can have several powers: fire, water, earth or air. |
| | A zebra's stripes can be "white on black" or "black on white". |

The YAML key is the setting's name with spaces turned into underscores (`theme_colour`). A setting
is also named by its last word (`colour`), unless another setting shares that word or has it as
a value. Plurals name the same setting ("powers", "power"), unless the word is a value of another
one. The order of the sentences doesn't matter, except where it's said below. A colon can come
before the values: "The size can be: small, medium or large." "Several of", "one or more of", "at
least one of", "more than one of", "any number of" and "any combination of" say the same as "any
of". Before a colon, "multiple", "more than one" and "at least one" say the same as "several":
"multiple powers: fire or air". A value in quotes is kept as it's written, and the article before
it isn't part of it: `a "big one" or "The Works"` gives "big one" and "The Works".

In the YAML, a setting whose values are all numbers gets a number (`columns: 2`, `line_height:
1.5`), and one whose values are true and false gets true or false. Any other value is text, in
quotes where YAML needs them to keep it text (`newsletter: 'on'`, `year: '2026'`). That goes for
every value of a setting where only some are numbers ("1, 2 or auto"), or where one wouldn't come
back as it's written: 3.10 would become 3.1, and 007 would become 7. To let people write "on" and
"off" for true and false, add "On means true." and "Off means false."

In "By default, it is living.", "it" is the setting of the sentence before. A setting that already
has values only gets more with "can also be", which comes after the sentence that gives the first
ones: a second "can be" or "is either" is refused, to keep two different things apart (`check`
says how to name the second one).

When a possessive names something that's neither a setting nor a value ("A tree's leaves"), the
settings are about that thing, and the setting is an ordinary one (`leaves`). Only one such thing
is accepted, so that a typo like "A tre's leaves" doesn't go unnoticed. "A pizza can have several
toppings: …" says the same as "A pizza's toppings can be any of …", unless the word before the
colon names nothing, like "values" or "these".

"A pizza can have a thin crust or a thick crust." says the same as "A pizza's crust can be thin or
thick.": the word all the values end with names the setting, and the rest is the value (`crust:
thin`). The sentence stays about the pizza, with its values whole (`pizza: thin crust`), when they
don't all end with the same word ("a thin crust or extra cheese"), when there's only one value
and no other sentence about the pizza's crust, or when something else in the definitions goes
against it: the pizza or the crust is already a setting or a value there, or another sentence
uses a value as it's written ("A thick crust can have …", "Deep pan means thick crust."). `check`
shows which of the two you got.

### Rules between settings

"A leafless tree does not have leaves." (or "has no leaves", "cannot have leaves") keeps a setting
out when another one has some value: no `leaves` for a leafless tree. Unlike a setting that
belongs to a choice, the setting stays where it is in the YAML. With the definitions in
`examples/tree/`:

| Request | Result |
|---|---|
| A tree with red leaves. | `state: with leaves` (by default), `leaves: red` |
| A leafless tree. | `state: leafless` |
| A leafless tree with red leaves. | Question: "The state is leafless, which has no leaves. Which do you want?" 1) leafless, without the leaves 2) with leaves, red leaves |

A default gives way to the rule: if the state were leafless by default, "Red leaves." would give
`state: with leaves`, its only other value. A setting's name inside a value isn't counted as a
mention: "a tree with leaves" is the state "with leaves", not leaves of no colour.

When an answer breaks another rule, that one asks in turn. Each question is asked once: if the
answers contradict each other, the setting that's still in the way is left out. A rule can't be
about a setting that takes several values.

### Settings that belong to one choice

When a sentence is about a value of another setting, like "dragon", its setting only exists for
that choice. Its name comes from the noun the choices share ("a forked tongue or a normal tongue"
is a tongue), from a possessive ("a zebra's stripes"), or from the word before a colon ("several
powers: …"). In the YAML it goes under the choice, and the YAML only has the branch chosen. With
the definitions in `examples/animals/`, "I want a unicorn with fire and air powers." gives:

    animal: unicorn
    unicorn:
      powers:
      - fire
      - air
    state: living

`state` comes from its default, and a dragon's tongue and a zebra's stripes aren't there. A
request that gives only a setting of a choice makes that choice: "Something with a forked
tongue." gives `animal: dragon`. One that gives a setting of another choice than the one made,
like "A unicorn with a forked tongue.", gets a question: a unicorn without the tongue, or a
dragon with it. Two choices can each have a setting with the same name, like a dragon's tongue
and a zebra's tongue.

A sentence whose subject is a value of another setting is always about that choice, wherever the
two sentences are. So a setting can't have the name of a value. With "The mode can be depth or
light.", "The light can be on or off." would be about a light mode, without saying what of it can
be on or off, and `check` refuses it:

    ?? The light can be on or off.
       "light" is a value of mode: say what these are, like "A light's … can be …". For a setting of its own, give it a name that isn't a value.

If it is about the light mode, say what it has: "A light's glow can be on or off." gives `glow`
under `light`. If it's a setting of its own, name it otherwise: "The room light can be on or
off." A name can end with a value's word, and the setting then goes by its whole name. The same
goes for the words that "a forked tongue or a normal tongue" turns into values, forked and normal.

Apart from "it" and "can also be", the order only matters when two sentences lean on each other,
each one about a value or a part that the other one gives. In "A tree's leaves can be green or
red." and "The leaves' shape can be a tree or a heart.", the leaves could be the tree's, or the
tree could be one of the shapes. Such sentences are read in the order they're written, and the
first one says what the settings are about: here a tree, with leaves that have a shape. The other
way round, the settings would be about leaves, and `leaves` would go under the shape `tree`.

The choice can be one value of a list. With "The toppings can be any of cheese, ham or olives."
and "Ham can have a light smoke or a strong smoke.", "Cheese and a strong smoke." adds ham to the
toppings:

    toppings:
    - cheese
    - ham
    ham:
      smoke: strong

## Writing requests

Write normal sentences. nltoyaml looks for the settings and values you defined and ignores the
rest, so "I'd like a weekly newsletter that goes out on Friday mornings." is fine.

- Put text values in quotes: `The title is "Leaf".` Without quotes, nltoyaml offers its guess
  and asks. With more quotes than text settings named, a word of another one's name is enough:
  in `The sender name is "Le Petit Journal" and every subject starts with "[LPJ]".`, "subject"
  names the subject prefix.
- Say what you don't want, before or after it: `Use Liquid, not ERB.`, `Anything but red.`,
  `Red isn't right.` If that leaves a choice open, it asks. A "not" stops where another setting
  gets a clause of its own: in `I don't want a red theme and the border should be thin.`, the
  border is thin. A value that's a word like "none" or "no" is read as the value when the
  sentence names its setting: `The border should be none.`
- If two sentences set the same setting, it asks which value to keep. A setting that takes several
  values gathers them from every sentence instead, and "no fire power" takes one out.
- Settings left out get their default, if they have one.
- A number like 1.5, 9:00 or 16:9 is one word: `The line height is 1.5.` doesn't also set 5
  columns.
- A value inside a longer value of another setting isn't read: with stripes that can be "white
  on black", `The stripes are white on black.` doesn't also make the theme black. Nor is a value
  or a "not" inside a setting's name: `The text colour is navy.` doesn't set the format to text,
  and `The do not disturb mode is on.` turns it on.
- Nothing is read inside a web or an email address: `See https://example.com/red.` sets nothing.
- List items, paragraphs and several sentences per line all work. Headings, comments
  (`<!-- -->`) and fenced code blocks are skipped. Quote marks (`>`), bold, italics and links are
  read as plain text, and struck-out text is left out. Sentences aren't split after Dr., Mr.,
  Mrs., Ms., St., Prof., Jr., Sr., vs., etc., e.g. or i.e. A line that ends with a colon goes
  with what comes next: `Theme:`, then `- green` on the next line, is read as "Theme: green".

## Commands and options

    nltoyaml DEFINITIONS REQUEST.md [options]   turn a request into YAML
    nltoyaml DEFINITIONS FOLDER [-o DIR]        turn every request in a folder into YAML, never asking
    nltoyaml check DEFINITIONS                  show the settings the definitions give
    nltoyaml guide DEFINITIONS                  print a guide for the people who write requests
    nltoyaml define DEFINITIONS OUT.rb [-y]     write a ready settings file

| Option | |
|---|---|
| `-o FILE` | Where to write the YAML. Default `config.yml`; `-o -` prints it instead. With a folder of requests, a folder for the YAML files. |
| `-a FILE` | Save answers to questions in FILE and reuse them next time. With `-n`, open questions go there too. |
| `-y` | Save without the final "Is this correct?" question. |
| `-n` | Never ask: unclear sentences are rejected and nothing is saved. |
| `-v`, `-h` | Show the version, or the help. |

Files are read as UTF-8. Naming the definitions or the request as a file to write is refused, so
a slip can't overwrite them.

## Ready settings files

`nltoyaml define definitions.md settings.rb` writes the definitions as a Ruby settings file, which
you can edit by hand (for example to change how each setting is described with `say:`). Use it in
place of the definitions:

    nltoyaml settings.rb request.md

A settings file is read, never run. Only plain values in `SETTINGS` and `FILLER` count: strings,
numbers, lists, hashes, `words([...])` and constants holding those. Methods or script parts in
the file are ignored, and anything computed is refused with the line that isn't plain. A slip in
a file edited by hand is reported too, like an option that doesn't exist or a synonym for a word
that isn't one of the values.

## Using it from Ruby

To build your own way of asking, for example a web form, read a request and look at the open
questions. Each one comes with its choices (`nil` when any text will do):

    require "nltoyaml"

    schema = NLtoYAML.load("definitions.md")
    request = NLtoYAML::Request.new(schema).read(File.read("request.md"))
    request.config          # the settings read so far, as they go in the YAML
    request.values          # the same, flat, by key ("animal", "dragon.tongue"), each value as text
    request.problems.each do |result|
      result.problems.each do |question|
        puts "#{result.sentence}: #{question.prompt} #{question.choices.inspect}"
      end
    end

To give the answers, pass an asker to `Request.new`: `NLtoYAML::NoAsker.new(answers:
NLtoYAML::Answers.new("answers.yml"))` reads them from an answers file, or write your own, any
object with `choose(sentence, prompt, choices)` (returning the index of the choice) and
`text(sentence, prompt)`. The API docs (`yard`) have the details.

## Examples

`examples/` has a website, a newsletter, animals and a tree, each with definitions and a request,
and `examples/website/tricky.md`, a request with sentences that lead to questions. The animals use
settings that belong to one choice, a list and a default; the tree has a rule, and its request
breaks it, to show the question.

## Development

    rake test         # run the tests
    rake standalone   # build pkg/nltoyaml, a single file that only needs Ruby
    yard              # build the API docs in doc/
    rake build        # build pkg/nltoyaml-VERSION.gem
    rake release      # tag vVERSION, push the commits and the tag, push the gem to RubyGems

To release: bump `lib/nltoyaml/version.rb`, add the version to `CHANGELOG.md`, commit, then
`rake release`. It refuses to run with uncommitted changes, and skips the tag if it exists.

## License

MIT
