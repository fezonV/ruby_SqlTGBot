require_relative 'test_helper'

class WebDevCourseGemTest < Minitest::Test
  def test_from_returns_query
    assert_instance_of WebDevCourseGem::Query, WebDevCourseGem.from(:users)
  end

  def test_to_sql
    sql = WebDevCourseGem
          .from(:users)
          .select(:id, :name)
          .where(active: true)
          .order(:created_at, :desc)
          .limit(10)
          .to_sql

    assert_equal "SELECT id, name FROM users WHERE active = true ORDER BY created_at DESC LIMIT 10;", sql
  end

  def test_update_all
    sql = WebDevCourseGem
          .from(:users)
          .where(id: 7)
          .update_all(status: 'banned')

    assert_equal "UPDATE users SET status = 'banned' WHERE id = 7;", sql
  end
end
