module NLtoYAML
  # Reads every request (.md file) in a folder without asking anything, for when requests come
  # from several people.
  #
  # Each request gets its own answers file next to it (alice.md, alice.answers.yml). Questions
  # left open go there, to be answered before the next run. A request that needs no more answers
  # gets its YAML (alice.yml).
  class Batch
    # What happened to one request: :done, :waiting (for answers), :empty (nothing to set) or
    # :failed (one of its files can't be read: error says why). file is the YAML written when
    # done, or the answers file when waiting.
    Outcome = Struct.new(:request, :status, :file, :questions, :error)

    # @param schema [Schema]
    # @param folder [String] where the requests are
    # @param output [String, nil] where to write the YAML files; the requests' folder by default
    # @param skip [Array<String>] files in the folder that aren't requests, like the definitions
    def initialize(schema, folder, output: nil, skip: [])
      @schema = schema
      @folder = folder
      @output = output || folder
      @skip = skip.map { File.expand_path(_1) }
    end

    # @return [Array<String>] the requests in the folder, in name order
    def requests
      paths = Dir.glob("*.md", base: @folder).map { File.join(@folder, _1) }
      paths.reject { @skip.include?(File.expand_path(_1)) }
    end

    # Reads each request, writes its YAML or its open questions, and says how it went.
    #
    # @yieldparam outcome [Outcome] each request, as soon as it's read
    # @return [Array<Outcome>]
    def run
      requests.map do |path|
        outcome = read(path)
        yield outcome if block_given?
        outcome
      end
    end

    private

    def read(path)
      name = File.basename(path, ".md")
      answers_file = File.join(@folder, "#{name}.answers.yml")
      answers = Answers.new(answers_file)
      request = Request.new(@schema, NoAsker.new(answers:)).read(NLtoYAML.read_file(path))
      answers.save
      return Outcome.new(path, :waiting, answers_file, answers.open_count) if request.problems.any?
      return Outcome.new(path, :empty, nil, 0) if request.values.empty?

      yaml = File.join(@output, "#{name}.yml")
      File.write(yaml, request.config.to_yaml)
      Outcome.new(path, :done, yaml, 0)
    rescue Error => e
      Outcome.new(path, :failed, nil, 0, e.message)
    end
  end
end
