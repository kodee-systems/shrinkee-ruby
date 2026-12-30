# frozen_string_literal: true

require 'test_helper'
require 'tempfile'

class ProcessManyTest < StubTest
  def codes(results)
    results.map { |item| item.error.code }
  end

  def test_a_fatal_error_stops_the_run
    stub.script << StubApi.error(401, 'E_AUTH_INVALID_API_KEY')
    results = client.process_many(%w[one two three].map(&:b), concurrency: 1).to_a
    assert_equal 1, stub.calls.size
    assert_equal %w[E_AUTH_INVALID_API_KEY ABORTED_AFTER_FATAL ABORTED_AFTER_FATAL], codes(results)
  end

  def test_an_id_is_the_position_in_the_list
    results = client.process_many(Array.new(3, 'x'.b), concurrency: 1)
    assert_equal '012', results.map(&:id).join
  end

  def test_concurrency
    stub.delay = 0.3
    assert_equal 8, client.process_many(Array.new(8, 'x'.b), concurrency: 2).count(&:ok)
    assert_equal 2, stub.most_at_once
  end

  def test_the_list_is_read_only_to_fill_free_places
    pulled = []
    seen = nil
    stub.on_call = -> { seen ||= pulled.dup }
    files = Enumerator.new { |list| 4.times { |index| list << ((pulled << index) && "b#{index}".b) } }
    assert_equal 4, client.process_many(files, concurrency: 1).count(&:ok)
    assert_equal [0], seen
  end

  def test_a_file_over_the_limit_is_not_sent
    Tempfile.create do |huge|
      huge.truncate(Shrinkee::MAX_FILE_BYTES + 1)
      item = client.process_many([huge.path]).first
      assert_equal 'HTTP_LIMIT_EXCEEDED', item.error.code
      assert_equal huge.path, item.id
    end
    assert_empty stub.calls
  end

  def test_leaving_the_loop_ends_the_running_requests
    stub.on_call = -> { sleep(3) if stub.calls.size > 1 }
    before = Thread.list
    client.process_many(Array.new(3, 'x'.b), concurrency: 3).first
    assert_empty senders_since(before)
  end

  def senders_since(before)
    (Thread.list - before).select { |thread| thread.backtrace&.any?(/batch\.rb/) }
  end

  def test_a_wrong_value_is_refused_before_the_list_is_read
    files = Enumerator.new { flunk('the list was read') }
    assert_code('INVALID_REQUEST') { client.process_many(files, quality: 500) }
    assert_empty stub.calls
  end

  def test_a_caller_that_stops_ends_the_run
    pulled = 0
    files = Enumerator.new do |list|
      100_000.times do
        pulled += 1
        list << 'x'.b
      end
    end
    client.process_many(files, concurrency: 2).first(5)
    assert_operator pulled, :<, 100
    assert_operator stub.calls.size, :<, 50
  end
end
