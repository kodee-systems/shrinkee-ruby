# frozen_string_literal: true

require 'minitest/autorun'
require 'shrinkee'
require_relative 'stub_api'

# A test with its own stub of the API.
class StubTest < Minitest::Test
  attr_reader :stub

  def setup
    @stub = StubApi.new
  end

  def teardown
    stub.close
  end

  def client(**settings)
    Shrinkee::Client.new('test-key', base_url: stub.url, timeout: 10, **settings)
  end

  def assert_code(code, &)
    error = assert_raises(Shrinkee::ApiError, &)
    assert_equal code, error.code
    error
  end
end
