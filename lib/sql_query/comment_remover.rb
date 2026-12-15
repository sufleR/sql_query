# frozen_string_literal: true

require_relative 'lexer'

class SqlQuery
  # Service class responsible for removing SQL comments from queries
  # while preserving content within quoted strings.
  #
  # Supports comment syntax:
  # - Single-line comments: -- comment (and # comment for MySQL)
  # - Multi-line comments: /* comment */ (nested in PostgreSQL)
  #
  # Preserves content in quoted strings, quoted identifiers and
  # PostgreSQL dollar quotes. Quoting rules follow the database dialect,
  # see SqlQuery::Lexer.
  #
  # @example
  #   config = SqlQuery.config
  #   remover = CommentRemover.new(config)
  #   sql = "SELECT * FROM t -- comment\nWHERE id = 1"
  #   remover.remove(sql, for_logs: true)
  #   # => "SELECT * FROM t \nWHERE id = 1"
  #
  class CommentRemover
    # @param config [SqlQuery::Config]
    # @param dialect [Symbol] :postgresql, :mysql or :standard
    def initialize(config, dialect = :postgresql)
      @config = config
      @dialect = dialect
    end

    # Removes comments from SQL based on the configuration
    #
    # @param sql [String] the SQL string to process
    # @param for_logs [Boolean] whether the query is being prepared for logs
    # @return [String] SQL with comments removed (or unchanged based on config)
    def remove(sql, for_logs:)
      return sql unless @config.should_comments_be_removed?(for_logs: for_logs)
      return sql if @config.remove_comments == :none

      tokens = Lexer.new(@dialect).tokenize(sql)
      result = +''
      tokens.each_with_index do |token, index|
        append_token(result, token, tokens[index + 1])
      end
      result
    end

    private

    def append_token(result, token, next_token)
      if token.type == :line_comment && should_remove_oneline?
        nil
      elsif token.type == :block_comment && should_remove_multiline?
        # Keep tokens apart: SELECT a/*x*/FROM t must not become aFROM
        result << ' ' if separator_needed?(result, next_token)
      else
        result << token.text
      end
    end

    def separator_needed?(result, next_token)
      return false if result.empty? || next_token.nil?

      result[-1] !~ /\s/ && next_token.text[0] !~ /\s/
    end

    def should_remove_oneline?
      %i[oneline all].include?(@config.remove_comments)
    end

    def should_remove_multiline?
      %i[multiline all].include?(@config.remove_comments)
    end
  end
end
