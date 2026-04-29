

require_relative 'web_dev_course_gem'

class QueryBuilder

  TERMINAL_OPS = %i[to_sql count delete_all update_all].freeze

  attr_reader :table, :steps, :pending

  def initialize
    reset!
  end

  def reset!
    @table = nil
    @steps = []
    @pending = nil
  end

  def empty?
    @table.nil?
  end

  def set_table(table_name)
    @table = table_name.to_s.strip
  end

  def add_step(op, *args)
    @steps << [op, args]
  end

  def pop_step
    @steps.pop
  end

  def await(op, prompt)
    @pending = { op: op, prompt: prompt }
  end

  def awaiting?
    !@pending.nil?
  end

  def clear_pending
    @pending = nil
  end

  def build_query
    q = WebDevCourseGem.from(@table.to_sym)
    @steps.each do |op, args|
      q = q.public_send(op, *args)
    end
    q
  end

  def render(terminal_op, terminal_args = [])
    q = build_query
    case terminal_op
    when :to_sql, :count, :delete_all
      q.public_send(terminal_op)
    when :update_all
      q.update_all(terminal_args.first)
    end
  end

  def describe
    return "_Запрос пуст. Начните с команды /from <table>_" if empty?

    lines = ["*Текущий запрос:*", "`FROM #{@table}`"]
    @steps.each_with_index do |(op, args), i|
      lines << "#{i + 1}. `#{op}(#{format_args(args)})`"
    end
    lines << "\n_Шаги: #{@steps.size}_"
    lines.join("\n")
  end

  private

  def format_args(args)
    args.map do |a|
      case a
      when Hash   then a.map { |k, v| "#{k}: #{v.inspect}" }.join(', ')
      when Symbol then a.inspect
      when Array  then a.map(&:inspect).join(', ')
      else a.inspect
      end
    end.join(', ')
  end
end
