# Changelog

## Unreleased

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
  - Any kind of space goes between words, like the no-break spaces of pasted text.
  - The values of a list, and the questions, follow the order of the sentence.
- Markdown:
  - A line that ends with a colon goes with what comes next: "Theme:", then "- green".
  - A line that starts with "#1" isn't a heading, and a line of dashes under a sentence only
    separates: neither is skipped any more.
  - Any line break ends a line (a lone carriage return, a vertical tab from a word processor),
    and soft hyphens and zero-width spaces no longer split a word.
- Definitions:
  - A colon can come before the values: "The size can be: small, medium or large."
  - "Several of", "some of" and "many of" are read like "any of": "The sizes can be several of
    10, 20 or 30." gave a first value "of 10". They also follow "is" or "are", like "one or more
    of", and a colon after them keeps the list: "can be any of: …".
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
- The guide's example leaves out a sentence that wouldn't read back as what it says, and keeps
  the others.
- An answers file can start with `---`.
- `Schema.new` refuses two settings with the same key.

## 0.4.0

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

## 0.3.0

- `rake build` and `rake release` (Bundler's gem tasks).
- `define` writes shorter settings files: `shades: true` instead of a `shaded(...)` pattern, and
  FILLER only for words added to the built-in ones. Older files still load as before.
- `Reader::Result` takes keyword arguments (`Result.new(sentence:, settings:, …)`); reading its fields
  is unchanged.

## 0.2.1

- Fixed: an unknown value is looked for where values sit, after "be" or a colon. In "The colour
  of the theme should be gren", the question was about "theme"; now it's about "gren", and green
  is offered first.
- `nltoyaml -h` uses the README's words: DEFINITIONS, not SCHEMA.
- The Gemfile has the tools for working on the gem: YARD (with kramdown), RuboCop.

## 0.2.0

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

## 0.1.0

- First version, MIT license.
- Definitions in plain English (.md) or a ready settings file (.rb).
- Asks instead of rejecting unclear sentences.
- `--answers` to save and replay answers.
- `check`, `define` commands.
- `rake standalone` single-file build.
- Sentences no longer split after Dr., Mr., e.g. and similar.
