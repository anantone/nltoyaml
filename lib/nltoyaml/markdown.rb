module NLtoYAML
  # Splits Markdown into sentences.
  module Markdown
    SENTENCE = /(?:"[^"]*"|“[^”]*”|\b(?:Dr|Mrs?|Ms|St|Prof|Jr|Sr|vs|e\.g|i\.e)\.|[^.!?]|[.!?](?=\S))+[.!?]*/i
    private_constant :SENTENCE

    # Each list item and paragraph is split into sentences. Headings and fenced code are skipped.
    #
    # @param text [String]
    # @return [Array<String>]
    def self.sentences(text)
      chunks = [+""]
      fenced = false
      text.each_line(chomp: true) do |line|
        if line.match?(/\A\s*(?:```|~~~)/)
          fenced = !fenced
          chunks << +""
        elsif fenced
          next
        elsif (item = line[/\A\s*(?:[-*+]|\d+[.)])\s+(.*)/, 1])
          chunks << item
        elsif line.strip.empty? || line.start_with?("#")
          chunks << +""
        else
          chunks.last << " " << line.strip
        end
      end
      chunks.flat_map { _1.scan(SENTENCE) }.map(&:strip).reject(&:empty?)
    end
  end
end
