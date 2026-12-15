# frozen_string_literal: true

class SqlQuery
  # Splits SQL into tokens: plain code, quoted literals/identifiers and comments.
  #
  # CommentRemover and WhitespaceNormalizer both rely on it, so they always
  # agree with each other (and with the database) on where a string literal
  # starts and ends. Getting this wrong is a security problem: if a literal is
  # thought to end in a different place than the database thinks it does,
  # text inside a properly quoted value can be treated as a comment and
  # removed, which lets user input escape its quotes.
  #
  # Quoting rules depend on the database:
  # - postgresql: backslash is an escape only in E'...' strings
  #   (standard_conforming_strings), dollar quotes, nested block comments
  # - mysql: backslash escapes in '...' and "...", backtick identifiers,
  #   # comments, -- comments need a following whitespace
  # - standard (e.g. SQLite): SQL standard quoting only
  class Lexer # rubocop:disable Metrics/ClassLength
    Token = Struct.new(:type, :text) # type: :code, :quoted, :line_comment, :block_comment

    DIALECTS = {
      postgresql: {
        backslash_escapes: false, e_strings: true, dollar_quotes: true,
        nested_comments: true, hash_comments: false, backticks: false
      },
      mysql: {
        backslash_escapes: true, e_strings: false, dollar_quotes: false,
        nested_comments: false, hash_comments: true, backticks: true
      },
      standard: {
        backslash_escapes: false, e_strings: false, dollar_quotes: false,
        nested_comments: false, hash_comments: false, backticks: false
      }
    }.freeze

    IDENT_CHAR = /[[:alnum:]_$]/
    DOLLAR_TAG = /\A\$(?:[A-Za-z_][A-Za-z0-9_]*)?\$\z/

    def self.dialect_for(connection)
      name = connection.respond_to?(:adapter_name) ? connection.adapter_name.to_s.downcase : ''
      return :postgresql if name.include?('postg')
      return :mysql if name =~ /mysql|maria|trilogy/

      :standard
    end

    def initialize(dialect = :postgresql)
      @opts = DIALECTS.fetch(dialect)
    end

    # @param sql [String]
    # @return [Array<Token>]
    # rubocop:disable-next Metrics/AbcSize, Metrics/MethodLength
    def tokenize(sql)
      chars = sql.chars
      tokens = []
      code_start = 0
      i = 0

      while i < chars.length
        type, finish = scan_special(chars, i)
        if type
          tokens << Token.new(:code, chars[code_start...i].join) if code_start < i
          tokens << Token.new(type, chars[i...finish].join)
          i = code_start = finish
        else
          i += 1
        end
      end

      tokens << Token.new(:code, chars[code_start..].join) if code_start < chars.length
      tokens
    end

    private

    # Hand-written scanner: kept as explicit loops so the quoting rules are easy to audit.
    # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    # rubocop:disable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity

    # Returns [type, end_index] when a comment or quoted token starts at pos.
    def scan_special(chars, pos)
      char = chars[pos]
      next_char = chars[pos + 1]

      case char
      when '-'
        [:line_comment, line_end(chars, pos)] if next_char == '-' && double_dash_comment?(chars, pos)
      when '#'
        [:line_comment, line_end(chars, pos)] if @opts[:hash_comments]
      when '/'
        [:block_comment, block_end(chars, pos)] if next_char == '*'
      when "'"
        [:quoted, quote_end(chars, pos, "'", backslash_escapes?(chars, pos))]
      when '"'
        [:quoted, quote_end(chars, pos, '"', @opts[:backslash_escapes])]
      when '`'
        [:quoted, quote_end(chars, pos, '`', false)] if @opts[:backticks]
      when '$'
        dollar_quote(chars, pos)
      end
    end

    # MySQL needs whitespace (or end of input) after --
    def double_dash_comment?(chars, pos)
      return true unless @opts[:hash_comments]

      after = chars[pos + 2]
      after.nil? || after =~ /\s/
    end

    # The newline itself is not part of the comment.
    def line_end(chars, pos)
      j = pos
      j += 1 while j < chars.length && chars[j] != "\n"
      j
    end

    def block_end(chars, pos)
      depth = 1
      j = pos + 2
      while j < chars.length
        if chars[j] == '*' && chars[j + 1] == '/'
          depth -= 1
          j += 2
          return j if depth.zero?
        elsif @opts[:nested_comments] && chars[j] == '/' && chars[j + 1] == '*'
          depth += 1
          j += 2
        else
          j += 1
        end
      end
      chars.length
    end

    def quote_end(chars, pos, quote, backslash)
      j = pos + 1
      while j < chars.length
        if backslash && chars[j] == '\\'
          j += 2
        elsif chars[j] == quote
          return j + 1 unless chars[j + 1] == quote

          j += 2 # doubled quote is an escaped quote
        else
          j += 1
        end
      end
      chars.length
    end

    # PostgreSQL: backslash escapes only in E'...' (not when E ends an identifier)
    def backslash_escapes?(chars, pos)
      return true if @opts[:backslash_escapes]
      return false unless @opts[:e_strings] && pos.positive? && chars[pos - 1] =~ /[eE]/

      pos < 2 || chars[pos - 2] !~ IDENT_CHAR
    end

    # $$...$$ or $tag$...$tag$; not $1 parameters and not $ inside identifiers
    def dollar_quote(chars, pos)
      return unless @opts[:dollar_quotes]
      return if pos.positive? && chars[pos - 1] =~ IDENT_CHAR

      k = pos + 1
      k += 1 while k < chars.length && chars[k] =~ /[A-Za-z0-9_]/
      return unless chars[k] == '$'

      tag_chars = chars[pos..k]
      return unless tag_chars.join =~ DOLLAR_TAG

      j = pos + tag_chars.length
      while j < chars.length
        return [:quoted, j + tag_chars.length] if chars[j, tag_chars.length] == tag_chars

        j += 1
      end
      [:quoted, chars.length]
    end
    # rubocop:enable Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    # rubocop:enable Metrics/AbcSize, Metrics/MethodLength
  end
end
