# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SqlQuery::WhitespaceNormalizer do
  let(:normalizer) { described_class.new }

  it 'collapses whitespace outside of quotes' do
    sql = "SELECT *\n  FROM  users\n  WHERE name = '  John  '"
    expect(normalizer.normalize(sql)).to eq("SELECT * FROM users WHERE name = '  John  '")
  end

  it 'turns -- comments into block comments so they do not swallow the query' do
    sql = "SELECT * -- all columns\nFROM t"
    expect(normalizer.normalize(sql)).to eq('SELECT * /* all columns */ FROM t')
  end

  it 'breaks up comment delimiters inside converted comments' do
    sql = "SELECT 1 -- a */ b /* c\nFROM t"
    expect(normalizer.normalize(sql)).to eq('SELECT 1 /* a * / b / * c */ FROM t')
  end

  it 'does not create MySQL executable comments' do
    sql = "SELECT 1 # !DROP\nFROM t"
    expect(described_class.new(:mysql).normalize(sql)).to eq('SELECT 1 /* !DROP */ FROM t')
  end

  it 'preserves whitespace inside dollar-quoted bodies' do
    sql = "DO $$\nBEGIN\n  -- note\n  PERFORM 1;\nEND\n$$;"
    expect(normalizer.normalize(sql)).to eq("DO $$\nBEGIN\n  -- note\n  PERFORM 1;\nEND\n$$;")
  end

  it 'preserves whitespace inside E-strings with escaped quotes' do
    sql = "SELECT E'it\\'s  two  spaces'\nFROM t"
    expect(normalizer.normalize(sql)).to eq("SELECT E'it\\'s  two  spaces' FROM t")
  end

  it 'keeps backslash as a plain character in PostgreSQL strings' do
    sql = "SELECT 'x\\'\n,  'a  b'"
    expect(normalizer.normalize(sql)).to eq("SELECT 'x\\' , 'a  b'")
  end
end
