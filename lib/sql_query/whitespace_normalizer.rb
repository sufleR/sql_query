# frozen_string_literal: true

require_relative 'lexer'

class SqlQuery
  # Service class responsible for normalizing whitespace in SQL queries
  # while preserving content within quoted strings.
  #
  # Collapses whitespace (spaces, tabs, newlines) outside of quoted strings,
  # quoted identifiers and dollar quotes into single spaces, so the query fits
  # on one line. Single-line comments that are still present are rewritten
  # as block comments, otherwise they would swallow the rest of the query.
  #
  # @example
  #   normalizer = WhitespaceNormalizer.new
  #   sql = "SELECT *\n  FROM  users\n  WHERE name = '  John  '"
  #   normalizer.normalize(sql)
  #   # => "SELECT * FROM users WHERE name = '  John  '"
  class WhitespaceNormalizer
    # @param dialect [Symbol] :postgresql, :mysql or :standard
    def initialize(dialect = :postgresql)
      @dialect = dialect
    end

    # Normalizes whitespace in the given SQL string
    #
    # @param sql [String] the SQL string to normalize
    # @return [String] the normalized SQL string
    def normalize(sql)
      Lexer.new(@dialect).tokenize(sql).each_with_object(+'') do |token, result|
        case token.type
        when :quoted then result << token.text
        when :line_comment then append_collapsed(result, line_to_block_comment(token.text))
        else append_collapsed(result, token.text)
        end
      end
    end

    private

    def append_collapsed(result, text)
      collapsed = text.gsub(/\s+/, ' ')
      collapsed = collapsed[1..] if collapsed.start_with?(' ') && result.end_with?(' ')
      result << collapsed
    end

    # "-- note" => "/* note */". Spaces around the body keep it a plain
    # comment (MySQL runs /*! ... */ and treats /*+ ... */ as hints), and
    # comment delimiters inside the body are broken up so it cannot end early.
    def line_to_block_comment(text)
      body = text.sub(/\A(--|#)/, '').gsub('*/', '* /').gsub('/*', '/ *')
      "/* #{body.strip} */"
    end
  end
end
