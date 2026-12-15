# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SqlQuery::CommentRemover do
  # Helper to create config with specific settings
  def build_config(remove_comments:, remove_comments_from: :all)
    config = SqlQuery::Config.new
    config.remove_comments = remove_comments
    config.remove_comments_from = remove_comments_from
    config
  end

  describe '#remove' do
    context 'with strategy :none' do
      let(:config) { build_config(remove_comments: :none) }
      let(:remover) { described_class.new(config) }

      it 'returns SQL unchanged' do
        sql = "SELECT * FROM t -- comment\nWHERE id = 1"
        expect(remover.remove(sql, for_logs: true)).to eq(sql)
      end
    end

    context 'with strategy :oneline' do
      let(:config) { build_config(remove_comments: :oneline) }
      let(:remover) { described_class.new(config) }

      it 'removes single-line comments' do
        sql = "SELECT * FROM t -- comment\nWHERE id = 1"
        expected = "SELECT * FROM t \nWHERE id = 1"
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end

      it 'removes comment at end of file without newline' do
        sql = 'SELECT * FROM t --comment'
        expected = 'SELECT * FROM t '
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end

      it 'keeps multi-line comments' do
        sql = "SELECT * FROM t /* comment */\nWHERE id = 1"
        expect(remover.remove(sql, for_logs: true)).to eq(sql)
      end

      it 'preserves -- in single-quoted strings' do
        sql = "SELECT '-- not a comment' FROM t"
        expect(remover.remove(sql, for_logs: true)).to eq(sql)
      end

      it 'preserves -- in double-quoted identifiers' do
        sql = 'SELECT "column--name" FROM t'
        expect(remover.remove(sql, for_logs: true)).to eq(sql)
      end

      it 'preserves -- in dollar-quoted strings' do
        sql = 'SELECT $$text with -- comment$$ FROM t'
        expect(remover.remove(sql, for_logs: true)).to eq(sql)
      end
    end

    context 'with strategy :multiline' do
      let(:config) { build_config(remove_comments: :multiline) }
      let(:remover) { described_class.new(config) }

      it 'removes multi-line comments' do
        sql = "SELECT * /* comment */ FROM t\nWHERE id = 1"
        expected = "SELECT *  FROM t\nWHERE id = 1"
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end

      it 'removes multi-line comments spanning multiple lines' do
        sql = "SELECT * /* comment\nspanning lines */ FROM t"
        expected = 'SELECT *  FROM t'
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end

      it 'keeps single-line comments' do
        sql = "SELECT * FROM t -- comment\nWHERE id = 1"
        expect(remover.remove(sql, for_logs: true)).to eq(sql)
      end

      it 'preserves /* */ in single-quoted strings' do
        sql = "SELECT '/* not a comment */' FROM t"
        expect(remover.remove(sql, for_logs: true)).to eq(sql)
      end

      it 'preserves /* */ in double-quoted identifiers' do
        sql = 'SELECT "column/* name */" FROM t'
        expect(remover.remove(sql, for_logs: true)).to eq(sql)
      end

      it 'preserves /* */ in dollar-quoted strings' do
        sql = 'SELECT $$text with /* comment */$$ FROM t'
        expect(remover.remove(sql, for_logs: true)).to eq(sql)
      end
    end

    context 'with strategy :all' do
      let(:config) { build_config(remove_comments: :all) }
      let(:remover) { described_class.new(config) }

      it 'removes both single-line and multi-line comments' do
        sql = "SELECT * /* inline */ FROM t -- end\nWHERE id = 1"
        expected = "SELECT *  FROM t \nWHERE id = 1"
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end

      it 'removes multiple comments of different types' do
        sql = "-- start\nSELECT /* c1 */ * /* c2 */ FROM t -- end"
        expected = "\nSELECT  *  FROM t "
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end

      it 'preserves comments in all quote types' do
        sql = "SELECT '-- c1', \"-- c2\", $$-- c3$$ FROM t"
        expect(remover.remove(sql, for_logs: true)).to eq(sql)
      end
    end

    context 'with escaped quotes' do
      let(:config) { build_config(remove_comments: :all) }
      let(:remover) { described_class.new(config) }

      it 'handles SQL-style escaped single quotes' do
        sql = "SELECT 'it''s' FROM t -- comment"
        expected = "SELECT 'it''s' FROM t "
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end

      it 'handles SQL-style escaped double quotes' do
        sql = 'SELECT "col""name" FROM t -- comment'
        expected = 'SELECT "col""name" FROM t '
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end

      it 'treats backslash as a plain character in PostgreSQL strings' do
        sql = "SELECT 'x\\' AS a, '--' AS b -- comment\nFROM t"
        expected = "SELECT 'x\\' AS a, '--' AS b \nFROM t"
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end

      it 'handles backslash-escaped quotes in PostgreSQL E-strings' do
        sql = "SELECT E'it\\'s -- x' FROM t -- comment"
        expected = "SELECT E'it\\'s -- x' FROM t "
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end

      it 'does not treat a quote after an identifier ending in e as an E-string' do
        sql = "SELECT name'x\\' -- comment"
        expected = "SELECT name'x\\' "
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end

      context 'with mysql dialect' do
        let(:remover) { described_class.new(config, :mysql) }

        it 'handles backslash-escaped quotes' do
          sql = "SELECT 'it\\'s' FROM t -- comment"
          expected = "SELECT 'it\\'s' FROM t "
          expect(remover.remove(sql, for_logs: true)).to eq(expected)
        end

        it 'handles backslash-escaped double quotes' do
          sql = 'SELECT "a\\"--b" FROM t -- comment'
          expected = 'SELECT "a\\"--b" FROM t '
          expect(remover.remove(sql, for_logs: true)).to eq(expected)
        end

        it 'removes # comments' do
          expect(remover.remove("SELECT 1 # comment\nFROM t", for_logs: true)).to eq("SELECT 1 \nFROM t")
        end

        it 'requires whitespace after --' do
          sql = 'SELECT 5--3 FROM t'
          expect(remover.remove(sql, for_logs: true)).to eq(sql)
        end

        it 'preserves comments in backtick identifiers' do
          sql = 'SELECT `a -- b` FROM t'
          expect(remover.remove(sql, for_logs: true)).to eq(sql)
        end
      end
    end

    context 'with nested and adjacent block comments' do
      let(:config) { build_config(remove_comments: :all) }
      let(:remover) { described_class.new(config) }

      it 'removes nested block comments (PostgreSQL)' do
        sql = 'SELECT /* outer /* inner */ still comment */ 1'
        expect(remover.remove(sql, for_logs: true)).to eq('SELECT  1')
      end

      it 'does not nest block comments in mysql' do
        sql = 'SELECT /* a /* b */ 1'
        expect(described_class.new(config, :mysql).remove(sql, for_logs: true)).to eq('SELECT  1')
      end

      it 'keeps tokens separated when a comment sits between them' do
        expect(remover.remove('SELECT email/*c*/FROM t', for_logs: true)).to eq('SELECT email FROM t')
      end
    end

    context 'with dollar signs that are not dollar quotes' do
      let(:config) { build_config(remove_comments: :all) }
      let(:remover) { described_class.new(config) }

      it 'does not treat $ inside identifiers as a dollar quote' do
        sql = "SELECT 1 AS a$b$c -- comment\n, 2 AS d"
        expect(remover.remove(sql, for_logs: true)).to eq("SELECT 1 AS a$b$c \n, 2 AS d")
      end

      it 'does not treat positional parameters as dollar quotes' do
        sql = 'SELECT $1 -- comment'
        expect(remover.remove(sql, for_logs: true)).to eq('SELECT $1 ')
      end
    end

    context 'with dollar-quoted strings' do
      let(:config) { build_config(remove_comments: :all) }
      let(:remover) { described_class.new(config) }

      it 'preserves comments in simple dollar quotes' do
        sql = 'SELECT $$text with -- comment$$ FROM t'
        expect(remover.remove(sql, for_logs: true)).to eq(sql)
      end

      it 'preserves comments in tagged dollar quotes' do
        sql = 'SELECT $tag$text with /* comment */$tag$ FROM t'
        expect(remover.remove(sql, for_logs: true)).to eq(sql)
      end

      it 'handles multiple dollar-quoted strings' do
        sql = 'SELECT $$-- c1$$, $t$/* c2 */$t$ FROM t -- real comment'
        expected = 'SELECT $$-- c1$$, $t$/* c2 */$t$ FROM t '
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end

      it 'handles nested dollar quotes with different tags' do
        sql = 'SELECT $outer$text $inner$nested$inner$$outer$ FROM t'
        expect(remover.remove(sql, for_logs: true)).to eq(sql)
      end
    end

    context 'with inline comments' do
      let(:config) { build_config(remove_comments: :all) }
      let(:remover) { described_class.new(config) }

      it 'removes inline block comments' do
        sql = 'SELECT /* comment */ column FROM t'
        expected = 'SELECT  column FROM t'
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end

      it 'removes multiple inline comments' do
        sql = 'SELECT /* c1 */ col1, /* c2 */ col2 FROM t'
        expected = 'SELECT  col1,  col2 FROM t'
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end
    end

    context 'with comments containing quotes' do
      let(:config) { build_config(remove_comments: :all) }
      let(:remover) { described_class.new(config) }

      it 'handles single-line comments with quotes' do
        sql = "SELECT * FROM t -- comment with 'quotes' and \"more\"\nWHERE id = 1"
        expected = "SELECT * FROM t \nWHERE id = 1"
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end

      it 'handles multi-line comments with quotes' do
        sql = "SELECT * FROM t /* comment with 'quotes' and \"more\" */ WHERE id = 1"
        expected = 'SELECT * FROM t  WHERE id = 1'
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end
    end

    context 'with edge cases' do
      let(:config) { build_config(remove_comments: :all) }
      let(:remover) { described_class.new(config) }

      it 'handles empty SQL' do
        expect(remover.remove('', for_logs: true)).to eq('')
      end

      it 'handles SQL with only comments' do
        sql = "-- comment 1\n/* comment 2 */"
        expected = "\n"
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end

      it 'handles SQL with no comments' do
        sql = 'SELECT * FROM t WHERE id = 1'
        expect(remover.remove(sql, for_logs: true)).to eq(sql)
      end

      it 'handles comment-like patterns that are not comments' do
        sql = "SELECT * FROM t WHERE url = 'http://example.com' AND x = 1"
        expect(remover.remove(sql, for_logs: true)).to eq(sql)
      end

      it 'preserves newlines from removed single-line comments' do
        sql = "SELECT *\n-- comment\nFROM t"
        expected = "SELECT *\n\nFROM t"
        expect(remover.remove(sql, for_logs: true)).to eq(expected)
      end
    end

    context 'with remove_comments_from configuration' do
      let(:sql) { "SELECT * FROM t -- comment\nWHERE id = 1" }
      let(:expected) { "SELECT * FROM t \nWHERE id = 1" }

      context 'when remove_comments_from is :all' do
        let(:config) { build_config(remove_comments: :all, remove_comments_from: :all) }
        let(:remover) { described_class.new(config) }

        it 'removes comments for logs' do
          expect(remover.remove(sql, for_logs: true)).to eq(expected)
        end

        it 'removes comments for non-logs' do
          expect(remover.remove(sql, for_logs: false)).to eq(expected)
        end
      end

      context 'when remove_comments_from is :prepared_for_logs' do
        let(:config) { build_config(remove_comments: :all, remove_comments_from: :prepared_for_logs) }
        let(:remover) { described_class.new(config) }

        it 'removes comments for logs' do
          expect(remover.remove(sql, for_logs: true)).to eq(expected)
        end

        it 'keeps comments for non-logs' do
          expect(remover.remove(sql, for_logs: false)).to eq(sql)
        end
      end

      context 'when remove_comments_from is :none' do
        let(:config) { build_config(remove_comments: :all, remove_comments_from: :none) }
        let(:remover) { described_class.new(config) }

        it 'keeps comments for logs' do
          expect(remover.remove(sql, for_logs: true)).to eq(sql)
        end

        it 'keeps comments for non-logs' do
          expect(remover.remove(sql, for_logs: false)).to eq(sql)
        end
      end
    end
  end
end
