

module WebDevCourseGem
  VERSION = "0.1.0"

  class Query
    def initialize(table)
      @table = table
      @fields = ['*']
      @conditions = []
      @order_by = nil
      @limit_val = nil
      @updates = {}
      @where_not_conditions = []
      @or_conditions = []
      @group_by = nil
      @joins = []
    end

    def select(*fields)
      spawn.tap { |q| q.fields = fields.flatten.map(&:to_s) }
    end

    def where(conditions_hash)
      spawn.tap { |q| q.conditions += conditions_hash.to_a }
    end

    def where_not(conditions_hash)
      spawn.tap { |q| q.where_not_conditions += conditions_hash.to_a }
    end

    def or(conditions_hash)
      spawn.tap { |q| q.or_conditions += conditions_hash.to_a }
    end

    def order(field, direction = :asc)
      spawn.tap { |q| q.order_by = "#{field} #{direction.to_s.upcase}" }
    end

    def limit(number)
      spawn.tap { |q| q.limit_val = number.to_i }
    end

    def group(*fields)
      spawn.tap { |q| q.group_by = fields.flatten.map(&:to_s).join(', ') }
    end

    def join(table, on_condition = nil)
      spawn.tap do |q|
        if on_condition
          q.joins << "JOIN #{table} ON #{on_condition}"
        else
          q.joins << "JOIN #{table}"
        end
      end
    end

    def update_all(updates_hash)
      q = spawn
      q.updates = updates_hash
      q.send(:build_update_sql)
    end

    def count
      build_sql("SELECT COUNT(*) FROM #{@table}", include_order_limit: false)
    end

    def delete_all
      build_sql("DELETE FROM #{@table}", include_order_limit: false)
    end

    def to_sql
      build_sql("SELECT #{@fields.join(', ')} FROM #{@table}")
    end

    protected

    attr_accessor :fields, :conditions, :order_by, :limit_val, :updates,
                  :where_not_conditions, :or_conditions, :group_by, :joins

    private

    def spawn
      clone
    end

    def build_where
      clauses = []

      @conditions.each do |key, value|
        formatted_value = value.is_a?(String) ? "'#{value}'" : value
        clauses << "#{key} = #{formatted_value}"
      end

      @where_not_conditions.each do |key, value|
        formatted_value = value.is_a?(String) ? "'#{value}'" : value
        clauses << "#{key} != #{formatted_value}"
      end

      unless @or_conditions.empty?
        or_clauses = @or_conditions.map do |key, value|
          formatted_value = value.is_a?(String) ? "'#{value}'" : value
          "#{key} = #{formatted_value}"
        end
        clauses << "(#{or_clauses.join(' OR ')})"
      end

      return "" if clauses.empty?
      " WHERE " + clauses.join(" AND ")
    end

    def build_join
      return "" if @joins.empty?
      " " + @joins.join(" ")
    end

    def build_group
      return "" unless @group_by
      " GROUP BY #{@group_by}"
    end

    def build_update_sql
      set_clause = @updates.map do |key, value|
        formatted_value = value.is_a?(String) ? "'#{value}'" : value
        "#{key} = #{formatted_value}"
      end.join(', ')

      sql = "UPDATE #{@table} SET #{set_clause}"
      sql += build_where
      sql + ";"
    end

    def build_sql(base_sql, include_order_limit: true)
      sql = base_sql.dup
      sql += build_join
      sql += build_where
      sql += build_group
      if include_order_limit
        sql += " ORDER BY #{@order_by}" if @order_by
        sql += " LIMIT #{@limit_val}" if @limit_val
      end
      sql + ";"
    end
  end

  def self.from(table)
    Query.new(table)
  end

  class Error < StandardError; end
end
