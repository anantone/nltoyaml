require_relative "lib/nltoyaml/version"

Gem::Specification.new do |spec|
  spec.name = "nltoyaml"
  spec.version = NLtoYAML::VERSION
  spec.authors = ["anantone"]
  spec.summary = "Turn settings written in plain English into YAML, asking when something is unclear"
  spec.description = "Define your settings in plain English or in a ready settings file, write what you want " \
                     "in a Markdown file, and get YAML back. When a sentence could mean two things, it asks " \
                     "which one you meant. No AI model used: it runs on plain rules."
  spec.homepage = "https://codeberg.org/anantone/nltoyaml"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.3"
  spec.files = Dir.chdir(__dir__) do
    Dir["lib/**/*.rb", "bin/*", "examples/**/*", "README.md", "LICENSE", "CHANGELOG.md", ".yardopts"]
  end
  spec.bindir = "bin"
  spec.executables = ["nltoyaml"]
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["changelog_uri"] = "#{spec.homepage}/src/branch/main/CHANGELOG.md"
  spec.metadata["bug_tracker_uri"] = "#{spec.homepage}/issues"
  spec.metadata["rubygems_mfa_required"] = "true"
end
