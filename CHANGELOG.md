# Changelog

## Unreleased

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
