# Changelog

## Unreleased

- Reading requests: a quote left over after the text settings named have theirs goes to a text
  setting named by a word of its name, without a question: in `The sender name is "Le Petit
  Journal" and every subject should start with "[LPJ]".`, "subject" names the subject prefix.
- Reading requests: a name in the same clause as a quote or a value is nearer than one across a
  comma, a semicolon, "and", "but", "or", "so" or "then", however many words away: `Subjects
  start with "[LPJ]" and the sender name is "Le Petit Journal".` no longer asks.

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
