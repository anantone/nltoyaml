# Changelog

## 0.5.1 (2026-12-24)

- Reading requests, when a value is turned down by the verb after it ("Red isn't right."):
  - The verb counts when it's written in full: "Red does not work.", "Red did not work.", "Red
    will not do." and "Red cannot be used." set red, where "Red doesn't work." turned it down.
    Not "do not", which gives an order more often than it follows a value. A verb in full isn't
    read when another value of the same setting is joined to that one by "and" or "or", or comes
    after the verb in its clause: "Monday or Tuesday will not work." asks which of the two, and
    "Red cannot replace blue." gives red, both as before. Like the short forms, a verb in full is
    taken for a "no" whatever comes after it, and follows the value from a next line in small
    letters: with a format that can be HTML or text, "HTML will not be a problem." now gives
    text, as "HTML won't be a problem." did, and so does "i want html" with "cannot wait to see
    it" on the next line.
  - A verb with just its first letter in capitals starts a new line of the request, and isn't
    read as following the value: with "The theme should be red" and "Don't use ERB or Serbea" on
    the next line, it asked which theme colour then. So "Red Isn't Right." no longer turns red
    down, where "Red isn't right." and "RED ISN'T RIGHT." do.
  - The "not" of a name isn't the verb of the value before it: with a "can't miss banner" that
    can be big or small, "A big can't miss banner." made it small.
- Reading requests, when a value is a filler word (one of `NLtoYAML::FILLER`, like "on", "it",
  "a" or "all"):
  - It's read as the value when the sentence names its setting, when it gives another value of
    that setting that isn't such a word, or when the word is the whole sentence. With a tracking
    that can be on or off, "Send it on Sunday." turned the tracking on. "Turn the tracking on."
    still does, and "Switch it from off to on." still asks which.
  - It's also read where its capitals make it stand out, if it has two letters or more: all in
    capitals anywhere, or, when it isn't the sentence's first word, with the capital it has in
    the definitions (any capital, for a word given with "means"). With a country that can be FR,
    IT or US, "Make it blue." set it to IT and "Tell us more." to US, and "We are based in the
    US." still gives US.
  - What's no longer read: such a word in a sentence that says nothing else of its setting, as
    in "Turn it on.", "Send it to all." or "I want plain emails." for a style that can be plain.
    The same goes for "may" in small letters, "May" as a first word, and a single letter like
    the "A" of "An A, please."
- The README said more than the code does in a few places, which are corrected: where a "not"
  after a value is read, what "it" stands for in a default and which of two defaults counts, how
  to write "can also be", where the order of "is also called" and "means" sentences matters, "A
  pizza can have a thin crust or a thick crust." when the pizza is a value of another setting,
  how a setting can still get the name of a value, and `-n`, which leaves the final "Is this
  correct?" in place. The help for `-n` no longer says "never ask".

## 0.5.0 (2026-12-23)

- In the YAML, a setting whose values are all numbers gets a number (`columns: 2`, not `columns:
  '2'`), and one whose values are true and false gets true or false. Other values stay text, like
  "on", "yes" or a text in quotes. So do all the values of a setting where only some are numbers,
  or where one wouldn't come back as it's written (3.10 would become 3.1). An app that compared
  such a value with `"2"` now gets `2`. `Request#config` holds the same types, and
  `Request#values` keeps the text.
- Reading requests:
  - A quote left over after the text settings named have theirs goes to a text setting named by
    a word of its name, without a question: in `The sender name is "Le Petit Journal" and every
    subject should start with "[LPJ]".`, "subject" names the subject prefix.
  - A name in the same clause as a quote or a value is nearer than one across a comma, a
    semicolon, "and", "but", "or", "so" or "then", however many words away: `Subjects start with
    "[LPJ]" and the sender name is "Le Petit Journal".` no longer asks.
  - A word with accented letters is one word: "on" was read in "garçon", "rich" in "Zürich", and
    the "No" of "Noël" as a negation.
  - A negation inside a hyphenated word isn't one: "no-reply", "no-nonsense", "never-ending".
  - A "not" stops where another setting gets a clause of its own: in "I don't want a red theme
    and the border should be thin.", the border is thin. Right before a name, it covers only
    that name: "No border and a green theme."
  - A value that's a word like "no" or "none" is read as the value only when the sentence names
    its setting: "No red theme, please." no longer sets a newsletter to no.
  - The guess for a text without quotes keeps the periods and commas inside it
    ("hello@example.com", "1.2", "Mr. Fox", "1,000 days"), and drops a stray quote mark.
  - Nothing is read inside a web or an email address: "See https://example.com/red." set red.
  - A number like 1.5, 3.10, 9:00 or 16:9 is one word: "The line height is 1.5." also set 5
    columns, and "The margin is 10.5." was read as 10. One that isn't a value is asked about
    whole.
  - A value inside a longer value of another setting isn't read: with stripes that can be "white
    on black", "The stripes are white on black." also made the theme black, and "Not white on
    black." turned down a white theme and a black one. The shorter value is the one read when
    the sentence names its setting and not the other's: with a mood that can be dark green,
    "The theme is dark green." gives a green theme and no mood.
  - A value inside a longer name isn't read either: with a format that can be HTML or text, "The
    text colour is navy." also set the format to text.
  - A negation inside a name isn't one: "The do not disturb mode is on." turned it off.
  - The question about a setting left without a value doesn't call one of its own values
    unknown, as in `I don't know "white". Which background colour did you mean?`, and after
    "not 1.5" it lists every other value, not only those that look like 1.5.
  - Any kind of space goes between words, like the no-break spaces of pasted text.
  - The values of a list, and the questions, follow the order of the sentence.
- Markdown:
  - A line that ends with a colon goes with what comes next: "Theme:", then "- green".
  - A line that starts with "#1" isn't a heading, and a line of dashes under a sentence only
    separates: neither is skipped any more.
  - Any line break ends a line (a lone carriage return, a vertical tab from a word processor),
    and soft hyphens and zero-width spaces no longer split a word.
- Questions: where a choice starts with a number, the choices have letters instead of numbers
  (`a) 2`, `b) 3`), on the terminal and in an answers file. At "1) 2", "2) 3", typing 2 gave
  the value 2, not the second choice, and at "1) 2 (new)", "2) 3 (earlier)" it gave 3. A number
  now only stands for itself: to keep the earlier of two numbers in an answers file, write `b`,
  not `2`.
- Answers: an answer that is neither choice of the question about which value to keep leaves
  it open, like any other question. It was replaced by the later value without a word.
- Definitions:
  - A colon can come before the values: "The size can be: small, medium or large."
  - "Several of", "some of" and "many of" are read like "any of": "The sizes can be several of
    10, 20 or 30." gave a first value "of 10". They also follow "is" or "are", like "one or more
    of", and a colon after them keeps the list: "can be any of: …".
  - "Any combination of", "more than one of" and "at least one of" are read like "any of" too.
    Before a colon, "multiple", "more than one" and "at least one" are read like "several":
    "multiple powers: fire or air".
  - "A pizza can have several toppings: cheese, ham or olives." gives a setting called
    "toppings", like "A pizza's toppings can be any of …", whatever the pizza is. It gave one
    called "pizza" unless pizza was a value of another setting. A word that names nothing keeps
    the sentence about its subject: "The size can have several values: small or large."
  - "A pizza can have a thin crust or a thick crust." gives a setting called "crust" that can be
    thin or thick, like "A pizza's crust can be thin or thick.", when the pizza is neither a
    setting nor a value. It gave a setting called "pizza" with the values "thin crust" and
    "thick crust": "The crust should be thick." found nothing, and a second sentence about what
    the pizza can have was refused. An app that read `pizza: thin crust` now gets `crust: thin`.
    The sentence is read as before when the values don't all end with the same word, when
    there's only one and no other sentence about the pizza's crust, when the pizza or the crust
    is already a setting or a value in the definitions, or when another sentence uses a value
    as it's written ("A thick crust can have …", "Deep pan means thick crust.", "By default, the
    pizza is thin crust."). As with "A pizza's crust", only one such thing is accepted: "A drink
    can have a small size or a large size." beside it is refused.
  - A sentence about a part is read after the one that says what it belongs to, wherever it is
    in the definitions. "The crust's edge can be soft or hard." before "A pizza's crust can be
    thin or thick." was refused, and "Ham can have a light smoke or a strong smoke." before "A
    pizza's toppings can be any of cheese, ham or olives." gave a setting called "ham".
  - A sentence whose subject is a value of another setting is about that value wherever it is,
    so it can't make a setting with the name of a value. "The light can be on or off." made a
    setting of its own before "A page's mode can be depth or light.", and was refused after it.
    It's refused in both places, and the message says what to do for a setting of its own: give
    it a name that isn't a value, like "the room light". The same goes for the words that "a
    forked tongue or a normal tongue" turns into values: "The normal can be big or small." made
    a setting. Two sentences that lean on each other, each about a value or a part the other one
    gives, are still read in the order they're written.
  - A value in quotes is kept as it's written, and the article before it isn't a value: `The
    title can be a "big one" or "The Works".` gave "a", "big one" and "Works". After "can be
    either" or "one of", the article isn't part of the first value: "The size can be either a
    small or a large." gave "a small".
  - A part named in the other number is the same setting: after "A tree's leaves can be green
    or red.", "A tree's leaf can also be yellow." made a second setting called "leaf". Without
    "also", it's refused like any second "can be".
  - An owner in the plural keeps its s: "The glasses' colour", "The boxes' lid" and "The boss'
    office" were read as a glasse's, a boxe's and a bo's, so "A box's size can be small or
    large." beside "The boxes' lid can be flat or round." was refused, and "The leaves' veins"
    made the settings about "a leave".
  - A setting isn't named by its last word when that word is a value of another setting, nor by
    a plural or singular that is one: with a mode that can be light, "The mode is light." asked
    which background light. Such a setting goes by its whole name, in requests and in "By
    default, the background light is on."
  - A word like "many" or "several" can be a value itself: "The count can be many or few."
  - A value keeps the colon inside it: "The ratio can be 16:9 or 4:3." gave "9" and "4:3". The
    colon after the name of a list needs its space: "several powers: fire or air".
  - A default said another way, like "(default: small)" or ", small by default", is reported
    with what to write, instead of being read as a value.
  - Names that end in s without being plurals, like "alias", "analysis" or "DNS", are written
    with "is", and names with accents have their plural ("cafés").
- Settings files:
  - `shades: false` turns shades off, numbers are read as values (`default: 2`), and options
    can have string keys.
  - Reported instead of ignored: an option that doesn't exist, a synonym for a word that isn't a
    value, a list as the default of a setting that takes one value, `only:` or `never:` about
    the setting itself, a key given twice, and an empty key, name or value.
  - The default of a setting that takes several values is always a list.
  - A setting keeps the hyphens and other marks of its name in questions and in the guide: from
    a file written by `define`, "e-mail format" was shown as "e mail format".
- The guide's example leaves out a sentence that wouldn't read back as what it says, and keeps
  the others.
- An answers file can start with `---`.
- `Schema.new` refuses two settings with the same key.

## 0.4.0 (2026-12-19)

- Reading requests:
  - A text without quotes is asked about first, and its words aren't read as anything else: "The
    title is Green Days." also made the theme green.
  - A value that's a word like "none", "no" or "never" is read as the value: "The border should
    be none."
  - A value turned down after it's named is left out, like one after "anything but": "Red isn't
    right.", "Anything but red."
  - Each quoted text goes to the name it's linked to, without a question: `The sender name is
    "A", the subject prefix "B".`
  - Common words like "I", "have" or "very" aren't taken for a shade or for an unknown value, and
    "leave" or "new" aren't taken for leaves or news.
  - Values are found whatever their case, also where the letters change ("STRASSE" for "Straße").
  - The question about an unknown word is now `I don't know "gren". Which theme colour did you
    mean?`, and shows the word without its quote marks. A saved answer to the old wording is
    asked again.
- Markdown: comments (`<!-- -->`), underlined headings and rules (`---`) are skipped. Quote marks
  (`>`), bold, italics, code marks and links are read as plain text, and struck-out text is left
  out. "etc." doesn't end a sentence.
- Files and commands:
  - Files that start with a byte order mark are read, UTF-16 included. A file that isn't UTF-8,
    or that can't be read or written, gets a plain message.
  - Naming the definitions or the request as a file to write (after `-o` or `-a`, or as the
    settings file of `define`) is refused instead of overwriting it.
  - `check -h` and `guide -h` show the help, and Ctrl-C ends with "Cancelled."
- Answers files:
  - An answer is read as it's written: `yes`, `on`, a date, or a text with a colon or a `#` need
    no quotes.
  - A sentence of any length keeps its answers, and a line that can't be read is reported with
    its number.
- Folders of requests:
  - A request or an answers file that can't be read is marked `!!` with the reason, and the
    others still go through. `Batch::Outcome` has `error`, and the status `:failed`.
  - The folder's name can have `[`, `{` or `*` in it.
- Definitions:
  - "(by default)" works after any value, wherever its sentence is.
  - A setting can belong to a value of a list: "Ham can have a light smoke or a strong smoke."
    A request that gives it adds ham to the list.
  - A rule about a setting that takes several values is refused: it never applied.
  - A key under another setting's key, a choice within a choice in a settings file, options of
    the wrong kind and a `say:` that isn't a sentence with `%s` get a message, not a Ruby error.
- Choices and rules:
  - Answers that change a choice leave one branch in the YAML, not two.
  - An answer that breaks another rule gets that rule's question. Each question is asked once:
    if the answers contradict each other, the setting that's still in the way is left out.
- `Setting#plural?`.
- Changelog and issues links in the gemspec.

## 0.3.0 (2026-12-19)

- `rake build` and `rake release` (Bundler's gem tasks).
- `define` writes shorter settings files: `shades: true` instead of a `shaded(...)` pattern, and
  FILLER only for words added to the built-in ones. Older files still load as before.
- `Reader::Result` takes keyword arguments (`Result.new(sentence:, settings:, …)`); reading its fields
  is unchanged.

## 0.2.1 (2026-12-19)

- Fixed: an unknown value is looked for where values sit, after "be" or a colon. In "The colour
  of the theme should be gren", the question was about "theme"; now it's about "gren", and green
  is offered first.
- `nltoyaml -h` uses the README's words: DEFINITIONS, not SCHEMA.
- The Gemfile has the tools for working on the gem: YARD (with kramdown), RuboCop.

## 0.2.0 (2026-12-18)

- For collecting requests from several people:
  - `nltoyaml guide DEFINITIONS` prints a guide for the people who write requests, with an
    example request checked to read without questions.
  - `nltoyaml DEFINITIONS FOLDER` reads every request in a folder without asking, writes a YAML
    file per finished request, and a `NAME.answers.yml` file per request with open questions.
  - With `-n -a FILE`, open questions are written to the answers file with their choices, to
    answer there and run again. An answer can be a choice, its number, or the text itself where
    "type it" is a choice.
- Open questions in `Reader::Result#problems` are `Reader::Question`s, with their choices.
- Richer definitions:
  - Settings that belong to one choice: "A dragon can have a forked tongue or a normal tongue."
    In the YAML they go under the choice (`dragon: {tongue: forked}`). A request that gives one
    makes its choice, and asks when another choice was made.
  - Settings that take several values: "several powers: …", "any of …".
  - Defaults: "By default, it is living." / "… by default." / "with leaves (by default) or
    leafless".
  - Rules between settings: "A leafless tree does not have leaves." A request that breaks one
    gets a question; a default that breaks one gives way.
  - A possessive about something that's neither a setting nor a value ("A tree's leaves") names
    an ordinary setting of the thing itself.
  - Possessives name a setting: "An animal's state", "A zebra's stripes".
  - "can have" works like "can be", and plurals name the same setting.
  - A second "can be" or "is either" for a setting that has values is refused, instead of mixing
    in the new values: "can also be" adds to them.
- A "not" that leaves one value picks it: "not dead" is living.
- `Request#config` is nested; `Request#values` has the values by key.
- `.rb` settings files are read, never run: only plain values in SETTINGS and FILLER count
  (strings, lists, hashes, `words([...])` and constants holding those). A file that computes
  its values is refused, with the line that isn't plain.
- Needs Ruby 3.3 or later.
- Fixed: on Ruby 3.3 and earlier, writing a settings file changed the filler words for the rest
  of the run, so "a green" could be read as a shade.
- Internal constants and helpers are now private. `Setting#say`, `#say=` and `#quoted` are gone:
  use `#say_template` and `#quoted?`.
- API docs with YARD.
- Homepage and source code links in the gemspec.

## 0.1.0 (2026-12-18)

- First version, MIT license.
- Definitions in plain English (.md) or a ready settings file (.rb).
- Asks instead of rejecting unclear sentences.
- `--answers` to save and replay answers.
- `check`, `define` commands.
- `rake standalone` single-file build.
- Sentences no longer split after Dr., Mr., e.g. and similar.
