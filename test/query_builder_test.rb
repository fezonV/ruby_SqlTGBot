require_relative 'test_helper'

class QueryBuilderTest < Minitest::Test
  def setup
    @builder = QueryBuilder.new
    @builder.set_table('users')
  end

  def test_select_query
    @builder.add_step(:select, :id, :name)
    @builder.add_step(:where, { active: true })
    @builder.add_step(:where_not, { age: 18 })
    @builder.add_step(:or, { admin: true, vip: true })
    @builder.add_step(:order, :created_at, :desc)
    @builder.add_step(:limit, 5)

    expected = "SELECT id, name FROM users WHERE active = true AND age != 18 AND (admin = true OR vip = true) ORDER BY created_at DESC LIMIT 5;"

    assert_equal expected, @builder.render(:to_sql)
  end

  def test_count_query_ignores_order_and_limit
    @builder.add_step(:where, { active: true })
    @builder.add_step(:order, :created_at, :desc)
    @builder.add_step(:limit, 5)

    assert_equal "SELECT COUNT(*) FROM users WHERE active = true;", @builder.render(:count)
  end

  def test_delete_query
    @builder.add_step(:where, { id: 10 })

    assert_equal "DELETE FROM users WHERE id = 10;", @builder.render(:delete_all)
  end

  def test_update_query
    @builder.add_step(:where, { id: 10 })

    assert_equal "UPDATE users SET status = 'blocked' WHERE id = 10;", @builder.render(:update_all, [{ status: 'blocked' }])
  end

  def test_join_and_group
    @builder.add_step(:select, :category)
    @builder.add_step(:join, 'orders', 'users.id = orders.user_id')
    @builder.add_step(:group, :category)

    expected = "SELECT category FROM users JOIN orders ON users.id = orders.user_id GROUP BY category;"

    assert_equal expected, @builder.render(:to_sql)
  end

  def test_pending_state
    refute @builder.awaiting?

    @builder.await(:where, 'text')

    assert @builder.awaiting?
    assert_equal :where, @builder.pending[:op]

    @builder.clear_pending

    refute @builder.awaiting?
  end

  def test_pop_step
    @builder.add_step(:where, { id: 10 })

    removed = @builder.pop_step

    assert_equal :where, removed[0]
    assert_empty @builder.steps
  end
end
