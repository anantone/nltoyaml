# NLtoYAML

Plain English settings in, YAML out. Asks when a sentence is unclear.

## Install

    gem build nltoyaml.gemspec
    gem install ./nltoyaml-0.1.0.gem

or `rake standalone` for a single `pkg/nltoyaml` file.

## Usage

    nltoyaml definitions.md request.md        # writes config.yml
    nltoyaml settings.rb request.md -o -      # ready settings file, print YAML
    nltoyaml check definitions.md
    nltoyaml define definitions.md out.rb

Options: `-o FILE`, `-a answers.yml` (save/replay answers), `-y` (no final confirm), `-n` (never ask).

Notes:

- A `.rb` settings file is run as Ruby code. Only use ones you trust.
- `-a` keeps only the answers used in the last run, so answers to deleted sentences go away.
- With `-n`, a sentence that needs an answer is rejected and nothing is saved. A setting changed by
  a later sentence isn't asked about: the later value wins, with a note.
- Sentences aren't split after Dr., Mr., Mrs., Ms., St., Prof., Jr., Sr., vs., e.g. or i.e.

## Definitions

    - The theme colour can be green, red or blue.
    - The theme colour is also called the color or the theme.
    - Shades like light green are read as the plain theme colour.
    - Embedded Ruby means ERB.
    - The title can be any text in quotes.

See `examples/`.

## Tests

    rake test

## License

MIT
