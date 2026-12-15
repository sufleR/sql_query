# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SqlQuery::Lexer do
  describe '.dialect_for' do
    def connection(name)
      double(adapter_name: name)
    end

    it { expect(described_class.dialect_for(connection('PostgreSQL'))).to eq(:postgresql) }
    it { expect(described_class.dialect_for(connection('PostGIS'))).to eq(:postgresql) }
    it { expect(described_class.dialect_for(connection('Mysql2'))).to eq(:mysql) }
    it { expect(described_class.dialect_for(connection('Trilogy'))).to eq(:mysql) }
    it { expect(described_class.dialect_for(connection('SQLite'))).to eq(:standard) }
    it { expect(described_class.dialect_for(Object.new)).to eq(:standard) }
  end

  describe '#tokenize' do
    def types(sql, dialect = :postgresql)
      described_class.new(dialect).tokenize(sql).map { |t| [t.type, t.text] }
    end

    it 'joins tokens back into the original SQL' do
      sql = "SELECT 'a''b', \"c\", $t$ -- x $t$, E'\\'' /* y /* z */ */ -- w\nFROM t"
      expect(described_class.new.tokenize(sql).map(&:text).join).to eq(sql)
    end

    it 'treats an unterminated string as running to the end' do
      expect(types("SELECT 'abc -- x")).to eq([[:code, 'SELECT '], [:quoted, "'abc -- x"]])
    end

    it 'treats an unterminated block comment as running to the end' do
      expect(types('SELECT /* abc')).to eq([[:code, 'SELECT '], [:block_comment, '/* abc']])
    end

    it 'handles multibyte characters' do
      expect(types("SELECT 'zażółć' -- gęślą")).to eq(
        [[:code, 'SELECT '], [:quoted, "'zażółć'"], [:code, ' '], [:line_comment, '-- gęślą']]
      )
    end
  end
end
