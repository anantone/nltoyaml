module NLtoYAML
  # Splits Markdown into sentences.
  module Markdown
    SENTENCE = /(?:"[^"]*"|“[^”]*”|\b(?:Dr|Mrs?|Ms|St|Prof|Jr|Sr|vs|etc|e\.g|i\.e)\.|[^.!?]|[.!?](?=\S))+[.!?]*/i
    COMMENT = /<!--.*?-->/m
    CONTROL = "\u0000-\u0008\u000B-\u001F\u007F".freeze
    QUOTE_MARKS = /\A\s*(?:>\s?)+/
    FENCE = /\A\s*(?:```|~~~)/
    HEADING = /\A {0,3}#/
    # A line of = or -, which makes a heading of the paragraph above it, or a rule like * * *.
    RULE = /\A\s*(?:=+|-+|(?:[-*_]\s*){3,})\s*\z/
    ITEM = /\A\s*(?:[-*+]|\d+[.)])\s+(.*)/
    # Quoted text (kept as it is), links (kept as their text), struck-out text (dropped), and the
    # marks of bold, italics and code.
    INLINE = /("[^"]*"|“[^”]*”)|!?\[([^\]]*)\]\([^)]*\)|~~.+?~~\s?|\*+(?=\S)|(?<=\S)\*+|`+
              |(?<![[:alnum:]])_+|_+(?![[:alnum:]])/x
    private_constant :SENTENCE, :COMMENT, :CONTROL, :QUOTE_MARKS, :FENCE, :HEADING, :RULE, :ITEM, :INLINE

    # Each list item and paragraph is split into sentences. Headings, comments and fenced code are
    # skipped, and so are the marks of quote blocks, bold, italics, code and links.
    #
    # @param text [String]
    # @return [Array<String>]
    def self.sentences(text)
      chunks = blocks(text).map { |block| block.gsub(INLINE) { Regexp.last_match(1) || Regexp.last_match(2) } }
      chunks.flat_map { _1.scan(SENTENCE) }.map(&:strip).grep(/[[:alnum:]]/)
    end

    # The lines that count: without comments, control characters, quote marks or fenced code.
    def self.lines(text)
      fenced = false
      text.gsub(COMMENT, "").each_line(chomp: true).map do |raw|
        line = raw.delete(CONTROL).sub(QUOTE_MARKS, "")
        fence = line.match?(FENCE)
        fenced = !fenced if fence
        fenced || fence ? "" : line
      end
    end

    # The list items and paragraphs, each on one line.
    def self.blocks(text)
      paragraph = nil
      lines(text).each_with_object([+""]) do |line, blocks|
        if line.strip.empty? || line.match?(HEADING)
          blocks << +""
        elsif line.match?(RULE)
          blocks.pop if blocks.last.equal?(paragraph)
          blocks << +""
        elsif (item = line[ITEM, 1])
          blocks << item
        else
          paragraph = blocks.last if blocks.last.empty?
          blocks.last << " " << line.strip
        end
      end
    end

    private_class_method :lines, :blocks
  end
end
