# frozen_string_literal: true

require 'erb'
require_relative 'sql_query/config'
require_relative 'sql_query/lexer'
require_relative 'sql_query/comment_remover'
require_relative 'sql_query/whitespace_normalizer'

class SqlQuery
  attr_reader :connection

  def initialize(file_name, options = {})
    unless file_name.is_a?(String) || file_name.is_a?(Symbol)
      raise ArgumentError, 'SQL file name should be String or Symbol'
    end

    @sql_filename = file_name
    @options = options
    @connection = options.try(:delete, :db_connection) ||
                  self.class.config.adapter.connection
    prepare_variables
  end

  def explain
    msg = "EXPLAIN for: \n#{sql}\n"
    msg += connection.explain(sql)
    pretty(msg)
  end

  def execute(prepare = true)
    to_execute = prepare ? prepared_for_logs : sql
    connection.execute(to_execute).entries
  end

  def exec_query(prepare = true)
    to_execute = prepare ? prepared_for_logs : sql
    connection.exec_query(to_execute).to_a
  end

  def sql
    @sql ||= apply_comment_removal(render_query, for_logs: false)
  end

  def pretty_sql
    pretty(sql.dup)
  end

  def quote(value)
    connection.quote(value)
  end

  def prepared_for_logs
    # Comments must be removed before collapsing to one line, otherwise a
    # `--` comment would swallow the rest of the query.
    @prepared_for_logs ||= WhitespaceNormalizer.new(sql_dialect).normalize(
      apply_comment_removal(render_query, for_logs: true)
    )
  end

  def partial(partial_name, partial_options = {})
    path, file_name = split_to_path_and_name(partial_name)
    self.class.new("#{path}/_#{file_name}",
                   @options.merge(partial_options)).sql
  end

  attr_writer :config

  def self.config
    @config ||= Config.new
  end

  def self.configure
    yield(config)
  end

  private

  def render_query
    ERB.new(File.read(file_path)).result(binding)
  end

  def split_to_path_and_name(file)
    if file.is_a?(Symbol)
      ['', file.to_s]
    else
      parts = file.rpartition('/')
      [parts.first, parts.last]
    end
  end

  def apply_comment_removal(sql, for_logs:)
    CommentRemover.new(self.class.config, sql_dialect).remove(sql, for_logs: for_logs)
  end

  def sql_dialect
    @sql_dialect ||= Lexer.dialect_for(connection)
  end

  def pretty(value)
    # override inspect to be more human readable from console
    # code copy from ActiveRecord
    # https://github.com/rails/rails/blob/master/activerecord/lib/active_record/explain.rb#L30
    def value.inspect
      self
    end
    value
  end

  def prepare_variables
    return if @options.blank?

    @options.each do |k, v|
      instance_variable_set("@#{k}", v)
    end
  end

  def file_path
    files = Dir.glob(path)
    if files.empty?
      raise "File not found: #{@sql_filename}"
    elsif files.size > 1
      raise "More than one file found: #{files.join(', ')}"
    else
      files.first
    end
  end

  def path
    if @sql_file_path.present?
      tmp_path = @sql_file_path
    else
      root = defined?(Rails) ? Rails.root.to_s : Dir.pwd
      tmp_path = "#{root}#{self.class.config.path}"
    end
    tmp_path += "/#{@sql_filename}.{sql.erb,erb.sql}"
    tmp_path
  end
end
