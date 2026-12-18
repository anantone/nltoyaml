require "optparse"
require_relative "../nltoyaml"

module NLtoYAML
  class CLI
    USAGE = <<~TEXT.freeze
      Usage:
        nltoyaml SCHEMA REQUEST.md [options]    turn a request into YAML
        nltoyaml check SCHEMA                   show the settings a schema defines
        nltoyaml define SCHEMA OUT.rb [-y]      write a ready settings file

      SCHEMA is either plain-English definitions (.md) or a ready settings file (.rb).

    TEXT

    def initialize(input: $stdin, out: $stdout, err: $stderr)
      @input = input
      @out = out
      @err = err
    end

    def run(argv)
      case argv.first
      when "check" then check(argv.drop(1))
      when "define" then define(argv.drop(1))
      else convert(argv)
      end
    rescue Error, OptionParser::ParseError, SystemCallError, Psych::Exception => e
      error(e.message)
    end

    private

    Options = Struct.new(:output, :yes, :questions, :answers, :show)

    def convert(argv)
      options = Options.new("config.yml", false, true, nil, nil)
      parser = convert_parser(options)
      schema_path, request_path, *extra = parser.parse(argv)
      return show(options.show, parser) if options.show
      return error(parser.help) unless request_path && extra.empty?

      ui = options.output == "-" ? @err : @out
      schema = load_schema(schema_path, ui) or return 1
      answers = options.answers && Answers.new(options.answers)
      request = read_request(ui, schema, request_path, options.questions, answers)
      problems = request.problems.size
      return error("\n#{problems} sentence(s) still need an answer. Nothing saved.") if problems.positive?
      return error("\nNo settings found.") if request.config.empty?

      finish(ui, schema, request, options, answers)
    end

    def read_request(ui, schema, path, questions, answers)
      asker = questions ? TerminalAsker.new(input: @input, out: ui, answers:) : NoAsker.new(answers:)
      Request.new(schema, asker).read(read_file(path)) { report(ui, _1) }
    end

    def convert_parser(options)
      OptionParser.new do |o|
        o.banner = USAGE
        o.on("-o", "--output FILE", "Where to write the YAML (default: config.yml, - for the screen)") do |file|
          options.output = file
        end
        o.on("-a", "--answers FILE", "Reuse the answers saved in FILE, and save new ones there") do |file|
          options.answers = file
        end
        o.on("-y", "--yes", "Save without the final confirmation") { options.yes = true }
        o.on("-n", "--no-questions", "Never ask: unclear sentences are rejected") { options.questions = false }
        o.on("-v", "--version", "Show the version") { options.show = :version }
        o.on("-h", "--help", "Show this help") { options.show = :help }
      end
    end

    def show(what, parser)
      @out.puts(what == :version ? VERSION : parser.help)
      0
    end

    def finish(ui, schema, request, options, answers)
      summary(ui, schema, request)
      return error("Cancelled.") unless options.yes || confirm?(ui, "Is this correct? [y/N] ")

      answers&.save
      save(request.config.to_yaml, options.output, ui)
    end

    def confirm?(ui, question)
      ui.print question
      @input.gets.to_s.strip.match?(/\Ay(es)?\z/i)
    end

    def check(argv)
      path, *extra = argv
      return error(USAGE) unless path && extra.empty?

      schema = load_schema(path, @out) or return 1
      @out.puts "Settings from #{path}:"
      describe(schema)
      0
    end

    def define(argv)
      yes = argv.delete("-y") || argv.delete("--yes")
      path, out, *extra = argv
      return error(USAGE) unless out && extra.empty?
      return error("#{out} should end in .rb") unless File.extname(out) == ".rb"

      schema = load_schema(path, @out) or return 1
      describe(schema)
      return error("Cancelled.") if File.exist?(out) && !yes && !confirm?(@out, "\nOverwrite #{out}? [y/N] ")

      save(Writer.ruby(schema), out, @out)
    end

    def load_schema(path, ui)
      raise Error, "No such file: #{path}" unless path && File.file?(path)
      return SettingsFile.load(path) if File.extname(path) == ".rb"

      definitions = Definitions.new(read_file(path))
      definitions.problems.each { ui.puts "?? #{_1.sentence}", "   #{_1.message}" }
      return definitions.schema if definitions.problems.empty?

      error("\n#{definitions.problems.size} definition(s) not understood.")
      nil
    end

    def read_file(path)
      raise Error, "No such file: #{path}" unless File.file?(path)

      File.read(path, encoding: "UTF-8")
    end

    def report(ui, result)
      if result.skipped
        ui.puts "-- #{result.sentence}", "   nothing to set, skipped"
      elsif !result.ok?
        ui.puts "?? #{result.sentence}"
        result.problems.each { ui.puts "   needs an answer: #{_1}" }
      else
        report_ok(ui, result)
      end
    end

    def report_ok(ui, result)
      ui.puts "ok #{result.sentence}"
      result.settings.each do |key, value|
        ui.puts "   #{key}: #{value}#{"   !! overrides earlier value" if result.overrides.include?(key)}"
      end
      result.kept.each { |key, value| ui.puts "   #{key}: kept #{value} from earlier" }
      result.ignored.each { ui.puts %(   ignored "#{_1}") }
      ui.puts "   nothing set" if result.settings.empty? && result.kept.empty? && result.ignored.empty?
    end

    def summary(ui, schema, request)
      ui.puts "\nHere is what I understood:"
      request.config.each do |key, value|
        ui.puts "  #{schema[key].describe(value)}"
        ui.puts %(    !! you wrote "#{request.notes[key]}", read as plain #{value}) if request.notes[key]
      end
      skipped = request.skipped.map { %("#{_1.sentence}") }
      ui.puts "  Skipped, nothing to set: #{skipped.join(", ")}" if skipped.any?
    end

    def describe(schema)
      schema.settings.each do |s|
        allowed = s.quoted? ? "any text in quotes" : s.choices.map { with_synonyms(s, _1) }.join(", ")
        @out.puts "  #{s.key}: #{allowed}#{" (shades allowed)" if s.qualifiers}"
        @out.puts "    named by: #{s.names.join(", ")}"
      end
      schema.shared_values.each do |value, a, b|
        @out.puts %(  "#{value}" fits both #{a.phrase} and #{b.phrase}: you'll be asked when it's unclear)
      end
    end

    def with_synonyms(setting, choice)
      others = setting.values.select { |word, value| value == choice && word != NLtoYAML.normalize(choice) }.keys
      others.any? ? "#{choice} (or #{others.join(", ")})" : choice
    end

    def save(text, output, ui)
      if output == "-"
        @out.print text
      else
        File.write(output, text)
        ui.puts "Saved #{output}"
      end
      0
    end

    def error(message)
      @err.puts message
      1
    end
  end
end
