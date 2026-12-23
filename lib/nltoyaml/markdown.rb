module NLtoYAML
  # Splits Markdown into sentences.
  module Markdown
    SENTENCE = /(?:"[^"]*"|“[^”]*”|#{ABBREVIATION}|[^.!?]|[.!?](?=\S))+[.!?]*/
    COMMENT = /<!--.*?-->/m
    # Control characters, and marks nobody sees that would split a word: soft hyphens, zero-width
    # spaces, word joiners and stray byte order marks.
    UNSEEN = "\u0000-\u0008\u000E-\u001F\u007F-\u009F\u00AD\u200B\u2060\uFEFF".freeze
    QUOTE_MARKS = /\A\s*(?:>\s?)+/
    FENCE = /\A\s*(?:```|~~~)/
    # Not "#1", which numbers a line.
    HEADING = /\A {0,3}#+(?!\d)/
    # A line of = or -, which makes a heading of the paragraph above it, or a rule like * * *.
    RULE = /\A\s*(?:=+|-+|(?:[-*_]\s*){3,})\s*\z/
    ITEM = /\A\s*(?:[-*+]|\d+[.)])\s+(.*)/
    # Quoted text (kept as it is), links (kept as their text), struck-out text (dropped), and the
    # marks of bold, italics and code.
    INLINE = /("[^"]*"|“[^”]*”)|!?\[([^\]]*)\]\([^)]*\)|~~.+?~~\s?|\*+(?=\S)|(?<=\S)\*+|`+
              |(?<![[:alnum:]])_+|_+(?![[:alnum:]])/x
    private_constant :SENTENCE, :COMMENT, :UNSEEN, :QUOTE_MARKS, :FENCE, :HEADING, :RULE, :ITEM, :INLINE

    # Each list item and paragraph is split into sentences. Headings, comments and fenced code are
    # skipped, and so are the marks of quote blocks, bold, italics, code and links. A line that
    # ends with a colon goes with what comes next: "Theme:", then "- green".
    #
    # @param text [String]
    # @return [Array<String>]
    def self.sentences(text)
      chunks = blocks(text).map { |block| block.gsub(INLINE) { Regexp.last_match(1) || Regexp.last_match(2) } }
      chunks.flat_map { _1.scan(SENTENCE) }.map(&:strip).grep(/[[:alnum:]]/)
    end

    # The lines that count: without comments, characters nobody sees, quote marks or fenced code.
    # Any kind of line break ends a line.
    def self.lines(text)
      fenced = false
      text.gsub(COMMENT, "").split(/\R/).map do |raw|
        line = raw.delete(UNSEEN).sub(QUOTE_MARKS, "")
        fence = line.match?(FENCE)
        fenced = !fenced if fence
        fenced || fence ? "" : line
      end
    end

    # The list items and paragraphs, each on one line. A line of = or - under a paragraph makes a
    # heading of it, unless it ends like a sentence: then the line is only there to separate.
    def self.blocks(text)
      paragraph = nil
      lines(text).each_with_object([+""]) do |line, blocks|
        case kind(line, blocks.last.end_with?(":"))
        when :gap then blocks << +""
        when :rule
          blocks.pop if blocks.last.equal?(paragraph) && !paragraph.match?(/[.!?]["”)]*\z/)
          blocks << +""
        when :item then blocks << line[ITEM, 1].strip
        when :text
          paragraph = blocks.last if blocks.last.empty?
          blocks.last << " " << (line[ITEM, 1] || line).strip
        end
      end
    end

    # What a line is. After a label, a line that ends with a colon, a blank line doesn't count and
    # a list item carries on the label's line.
    def self.kind(line, labelled)
      if line.match?(RULE) then :rule
      elsif line.strip.empty? || line.match?(HEADING) then (:gap unless labelled)
      elsif line.match?(ITEM) && !labelled then :item
      else :text
      end
    end

    private_class_method :lines, :blocks, :kind
  end
end
