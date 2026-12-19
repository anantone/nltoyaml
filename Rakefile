require "bundler/gem_tasks"
require "rake/testtask"

Rake::TestTask.new do |t|
  t.pattern = "test/*_test.rb"
end

task default: :test

desc "Build pkg/nltoyaml, one executable file that only needs Ruby"
task :standalone do
  inline = lambda do |path, seen|
    File.read(path).gsub(/^require_relative "(.+)"\n/) do
      file = File.expand_path("#{Regexp.last_match(1)}.rb", File.dirname(path))
      seen.add?(file) ? inline.call(file, seen) : ""
    end
  end
  body = inline.call(File.expand_path("lib/nltoyaml/cli.rb", __dir__), Set.new)
  mkdir_p "pkg"
  File.write("pkg/nltoyaml", "#!/usr/bin/env ruby\n#{body}\nexit NLtoYAML::CLI.new.run(ARGV)\n")
  chmod 0o755, "pkg/nltoyaml"
end
