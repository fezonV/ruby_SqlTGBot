require_relative 'test_helper'

class InputParserTest < Minitest::Test
  def test_parse_fields
    assert_equal [:id, :name, :email], InputParser.parse_fields('id, name, email')
  end

  def test_parse_conditions
    expected = {
      status: 'active',
      age: 18,
      price: 19.5,
      paid: true,
      deleted_at: nil
    }

    actual = InputParser.parse_conditions('status: active, age: 18, price: 19.5, paid: true, deleted_at: nil')

    assert_equal expected, actual
  end

  def test_parse_order_with_direction
    assert_equal [:created_at, :desc], InputParser.parse_order('created_at desc')
  end

  def test_parse_order_uses_asc_by_default
    assert_equal [:name, :asc], InputParser.parse_order('name')
  end

  def test_parse_limit
    assert_equal 10, InputParser.parse_limit('10')
  end

  def test_parse_limit_error
    assert_raises(ArgumentError) { InputParser.parse_limit('ten') }
  end

  def test_parse_join_with_on
    expected = ['users', 'articles.author_id = users.id']

    assert_equal expected, InputParser.parse_join('users ON articles.author_id = users.id')
  end
end
