# frozen_string_literal: true

require 'test_helper'
require 'time'

class RetriesTest < StubTest
  UUID = /\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/

  def test_a_retry_waits
    stub.script << StubApi.error(429, 'SERVER_BUSY', retry: 1)
    started = Time.now
    assert_equal 'ok-image', client.optimize('img'.b).data
    assert_operator Time.now - started, :>=, 0.9
  end

  def test_a_retry_reuses_the_idempotency_key
    stub.script << StubApi.error(429, 'SERVER_BUSY', retry: 0)
    client.optimize('img'.b)
    first, second = stub.calls.map { |call| call.headers['idempotency-key'] }
    assert_equal first, second
    assert_match UUID, first
  end

  def test_one_image_is_retried_twice
    3.times { stub.script << StubApi.error(429, 'SERVER_BUSY', retry: 0) }
    error = assert_code('SERVER_BUSY') { client.process('img'.b) }
    assert_equal 3, stub.calls.size
    assert_in_delta 0.0, error.retry_after
  end

  def test_each_file_of_many_is_retried_five_times
    6.times { stub.script << StubApi.error(503, 'TIME_LIMIT', retry: 0) }
    item = client.process_many(['img'.b]).first
    assert_equal 'TIME_LIMIT', item.error.code
    assert_equal 6, stub.calls.size
  end

  def test_the_daily_cap_is_not_retried
    stub.script << StubApi.error(429, 'DAILY_CAP_REACHED', retry: 40_000)
    assert_code('DAILY_CAP_REACHED') { client.process('img'.b) }
    assert_equal 1, stub.calls.size
  end

  def test_retry_after_as_a_date
    stub.script << StubApi.error(429, 'DAILY_CAP_REACHED', retry: (Time.now + 3600).httpdate)
    error = assert_code('DAILY_CAP_REACHED') { client.process('img'.b) }
    assert_in_delta 3600, error.retry_after, 30
  end

  def test_retry_after_that_is_not_digits_is_ignored
    stub.script << StubApi.error(503, 'TIME_LIMIT', retry: 'Infinity')
    assert_nil assert_code('TIME_LIMIT') { client(max_retries: 0).process('img'.b) }.retry_after
  end

  def test_max_retries_is_checked
    [-1, 1.5, '2'].each do |value|
      assert_raises(ArgumentError) { client(max_retries: value) }
    end
  end
end
