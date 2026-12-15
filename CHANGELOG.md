# SqlQuery change log

## 1.0.1 / 2026-12-15

* [Security] Fixed SQL injection introduced in 1.0.0 by comment removal. On PostgreSQL a quoted value ending with a backslash (e.g. `quote('x\\')`) made the comment remover treat a backslash as an escape, lose track of where string literals end, and strip `--...` from inside later quoted values, so a following value could be executed as SQL. Default configuration was affected. Upgrade from 1.0.0 is strongly recommended.

* [Fixed] `prepared_for_logs` (and therefore `execute` / `exec_query`) returned an empty or truncated query when the template contained `--` comments. Comments are now removed before the query is collapsed into a single line.

* [Fixed] Single-line comments kept in `prepared_for_logs` (`remove_comments_from: :none`, `remove_comments: :multiline`) no longer swallow the rest of the query (for example a `WHERE` clause); they are rewritten as `/* ... */`. This also affected 0.7.x.

* [Fixed] Comment removal and whitespace normalization now share one SQL lexer that follows the connection's database: PostgreSQL E-strings, nested block comments, dollar quotes (not `$1` parameters or `$` inside identifiers), MySQL backslash escapes, backtick identifiers and `#` comments.

* [Fixed] Removing a block comment no longer glues neighbouring tokens together (`email/*c*/FROM` became `emailFROM`).

* [Fixed] Whitespace inside dollar-quoted bodies and E-strings is preserved in `prepared_for_logs`, so `--` comments inside function bodies no longer break them.

## 1.0.0 / 2026-12-15

* [Added] Configurable SQL comment removal feature with `remove_comments` and `remove_comments_from` configuration options. Supports selective removal of single-line (`--`) and multi-line (`/* */`) comments while preserving comments within quoted strings (single, double, and PostgreSQL dollar quotes). Addresses https://github.com/sufleR/sql_query/issues/20

* [Changed] Minimum supported Ruby version is now 2.7 (matches the CI test matrix).

* [Fixed] Whitespace normalization now properly supports multiline ERB blocks. Previously, `prepared_for_logs` would corrupt SQL templates containing multiline ERB code blocks (e.g., `<% ... %>`) by normalizing whitespace before ERB processing. The new `WhitespaceNormalizer` class renders ERB first, then intelligently collapses whitespace while preserving content within SQL quoted strings (single quotes, double quotes, and escaped quotes).

## 0.7.4 / 2024-04-20

* [Added] Remove upper restriction for rails

## 0.7.3 no changes

## 0.7.2 / 2022-01-23

* [Added] rails 7.0 as supported version https://github.com/sufleR/sql_query/pull/12

## 0.7.1 / 2021-12-14

* [Added] rails 6.1 as supported version https://github.com/sufleR/sql_query/pull/10

## 0.7.0 / 2020-08-04

* [Added] support for exec_query from ActiveRecord https://github.com/sufleR/sql_query/pull/7


## 0.6.0 / 2017-03-30

* [Added] possibility to override path where gem will look for sql file.

## 0.5.0 / 2016-04-26

* [Added] possibility to overwrite default connection class and connection directly using db_connection option.

## 0.4.0 / 2016-01-20

* [Added] execute will accept boolean attribute.
When set to false it will use raw query instead of prepared for logs.
By default it will be set to true.

## 0.3.0 / 2015-12-10

* [Added] support for partials

## 0.2.1 / 2015-05-01

* [Added] support for activerecord >= 3.2

* [Deprecated]

* [Removed]

* [Fixed]

## 0.2.0 / 2015-05-01

* [Added] First argument in initialize as sql file name with path

* [Deprecated] 

* [Removed] sql_name and sql_path in options hash

* [Fixed]

## 0.1.0 / 2015-04-27

* [Added] support for .erb.sql extension
