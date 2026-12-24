require "optparse"
require_relative "../nltoyaml"

module NLtoYAML
  # The nltoyaml command.
  class CLI
    USAGE = <<~TEXT.freeze
      Usage:
        nltoyaml DEFINITIONS REQUEST.md [options]   turn a request into YAML
        nltoyaml DEFINITIONS FOLDER [-o DIR]        turn every request in a folder into YAML, never asking
        nltoyaml check DEFINITIONS                  show the settings the definitions give
        nltoyaml guide DEFINITIONS                  print a guide for the people who write requests
        nltoyaml define DEFINITIONS OUT.rb [-y]     write a ready settings file

      DEFINITIONS is plain-English definitions (.md) or a ready settings file (.rb).

    TEXT

    # @param input [IO] where answers are typed
    # @param out [IO] where results go
    # @param err [IO] where errors go
    def initialize(input: $stdin, out: $stdout, err: $stderr)
      @input = input
      @out = out
      @err = err
    end

    # Runs the command.
    #
    # @param argv [Array<String>] the command-line arguments
    # @return [Integer] the exit status
    def run(argv)
      command, *rest = argv
      return convert(argv) unless COMMANDS.include?(command)
      return show(:help, convert_parser(Options.new)) if rest.intersect?(%w[-h --help])

      send(command, rest)
    rescue Error, OptionParser::ParseError => e
      error(e.message)
    rescue SystemCallError => e
      error(e.message.sub(/ @ \w+/, ""))
    rescue Interrupt
      @err.puts "\nCancelled."
      130
    end

    private

    COMMANDS = %w[check define guide].freeze
    Options = Struct.new(:output, :yes, :questions, :answers, :show)
    private_constant :USAGE, :COMMANDS, :Options

    def convert(argv)
      options = Options.new(nil, false, true, nil, nil)
      parser = convert_parser(options)
      schema_path, request_path, *extra = parser.parse(argv)
      return show(options.show, parser) if options.show
      return error(parser.help) unless request_path && extra.empty?
      return batch(schema_path, request_path, options) if File.directory?(request_path)

      convert_one(schema_path, request_path, options)
    end

    def convert_one(schema_path, request_path, options)
      options.output ||= "config.yml"
      twice = named_twice([schema_path, request_path], [options.output, options.answers].compact)
      return error(twice) if twice

      ui = options.output == "-" ? @err : @out
      schema = load_schema(schema_path, ui) or return 1
      answers = options.answers && Answers.new(options.answers)
      request = read_request(ui, schema, request_path, options.questions, answers)
      return unanswered(ui, request, options.answers, answers) if request.problems.any?
      return error("\nNo settings found.") if request.values.empty?

      finish(ui, schema, request, options, answers)
    end

    # What's wrong when a file to write is also a file to read, or the other file to write.
    def named_twice(read, written)
      path = written.find { |file| (read + written).count { same_file?(file, _1) } > 1 }
      "#{path} would be overwritten: it's named twice in this command." if path
    end

    def same_file?(a, b) = File.expand_path(a) == File.expand_path(b) || File.identical?(a, b)

    def batch(schema_path, folder, options)
      return error("With a folder, each request gets its own answers file: leave out -a.") if options.answers
      if options.output && !File.directory?(options.output)
        return error("With a folder, -o should name a folder for the YAML files.")
      end

      schema = load_schema(schema_path, @out) or return 1
      outcomes = Batch.new(schema, folder, output: options.output, skip: [schema_path]).run { report_batch(_1) }
      return error("No requests (.md files) in #{folder}.") if outcomes.empty?

      batch_summary(outcomes)
    end

    def report_batch(outcome)
      name = File.basename(outcome.request)
      case outcome.status
      when :done then @out.puts "ok #{name}: saved #{outcome.file}"
      when :waiting then @out.puts "?? #{name}: #{outcome.questions} question(s) waiting in #{outcome.file}"
      when :failed then @out.puts "!! #{name}: #{outcome.error}"
      else @out.puts "-- #{name}: nothing to set"
      end
    end

    def batch_summary(outcomes)
      done = outcomes.count { _1.status == :done }
      @out.puts "\n#{done} of #{outcomes.size} request(s) done."
      return 0 if done == outcomes.size

      advice = { waiting: "Answer the questions in the answers files, then run the same command again.",
                 failed: "Fix the files marked !!, then run the same command again.",
                 empty: "A request with nothing to set names no setting: `nltoyaml guide` shows what can be set." }
      advice.each { |status, line| @out.puts line if outcomes.any? { _1.status == status } }
      1
    end

    def unanswered(ui, request, path, answers)
      # Questions about choices are asked once every sentence is read, after the report.
      request.problems.select { @reported_ok&.include?(_1) }.each do |result|
        ui.puts "?? #{result.sentence}"
        result.problems.each { ui.puts "   needs an answer: #{_1}" }
      end
      message = "\n#{request.problems.size} sentence(s) still need an answer. Nothing saved."
      if answers
        answers.save
        error("#{message}\nThe questions are in #{path}: answer them there, then run the same command again.")
      else
        error("#{message}\nAdd -a answers.yml to get the questions in a file, to answer later.")
      end
    end

    def read_request(ui, schema, path, questions, answers)
      asker = questions ? TerminalAsker.new(input: @input, out: ui, answers:) : NoAsker.new(answers:)
      Request.new(schema, asker).read(NLtoYAML.read_file(path)) { report(ui, _1) }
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
        o.on("-n", "--no-questions", "Ask nothing about the sentences: unclear ones are rejected") do
          options.questions = false
        end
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

    def guide(argv)
      path, *extra = argv
      return error(USAGE) unless path && extra.empty?

      schema = load_schema(path, @err) or return 1
      @out.print Guide.markdown(schema)
      0
    end

    def define(argv)
      yes = argv.delete("-y") || argv.delete("--yes")
      path, out, *extra = argv
      return error(USAGE) unless out && extra.empty?
      return error("#{out} should end in .rb") unless File.extname(out) == ".rb"

      twice = named_twice([path], [out])
      return error(twice) if twice

      schema = load_schema(path, @out) or return 1
      describe(schema)
      return error("Cancelled.") if File.exist?(out) && !yes && !confirm?(@out, "\nOverwrite #{out}? [y/N] ")

      save(Writer.ruby(schema), out, @out)
    end

    def load_schema(path, ui)
      return SettingsFile.load(path) if File.extname(path) == ".rb"

      definitions = Definitions.new(NLtoYAML.read_file(path))
      definitions.problems.each { ui.puts "?? #{_1.sentence}", "   #{_1.message}" }
      return definitions.schema if definitions.problems.empty?

      error("\n#{definitions.problems.size} definition(s) not understood.")
      nil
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
      (@reported_ok ||= []) << result
      ui.puts "ok #{result.sentence}"
      result.settings.each do |key, value|
        shown = Array(value).join(", ")
        ui.puts "   #{key}: #{shown}#{"   !! overrides earlier value" if result.overrides.include?(key)}"
      end
      result.kept.each { |key, value| ui.puts "   #{key}: kept #{value} from earlier" }
      result.ignored.each { ui.puts %(   ignored "#{_1}") }
      ui.puts "   nothing set" if result.settings.empty? && result.kept.empty? && result.ignored.empty?
    end

    def summary(ui, schema, request)
      ui.puts "\nHere is what I understood:"
      request.values.each_pair do |key, value|
        ui.puts "  #{schema[key].describe(value)}#{" (by default)" if request.defaulted.include?(key)}"
        ui.puts %(    !! you wrote "#{request.notes[key]}", read as plain #{value}) if request.notes[key]
        if (because = request.implied[key])
          ui.puts "    !! because of the #{schema[because].label}"
        end
      end
      skipped = request.skipped.map { %("#{_1.sentence}") }
      ui.puts "  Skipped, nothing to set: #{skipped.join(", ")}" if skipped.any?
    end

    def describe(schema)
      schema.settings.each { describe_setting(_1, schema) }
      schema.shared_values.each do |value, a, b|
        @out.puts %(  "#{value}" fits both #{a.label} and #{b.label}: you'll be asked when it's unclear)
      end
    end

    def describe_setting(s, schema)
      allowed = s.quoted? ? "any text in quotes" : s.choices.map { with_synonyms(s, _1) }.join(", ")
      @out.puts "  #{s.key}: #{allowed}#{" (shades allowed)" if s.qualifiers}#{" (any number of them)" if s.many?}"
      @out.puts "    named by: #{s.names.join(", ")}"
      describe_limits(s, schema)
      @out.puts "    by default: #{Array(s.default).join(", ")}" unless s.default.nil?
    end

    def describe_limits(s, schema)
      owner, value = s.owner
      @out.puts "    only when #{owner} #{schema[owner].many? ? "includes" : "is"} #{value}" if owner
      s.never&.each { |key, values| @out.puts "    not when #{key} is #{values.join(" or ")}" }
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
