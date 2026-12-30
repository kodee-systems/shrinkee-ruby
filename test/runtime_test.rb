# frozen_string_literal: true

require 'pp'
require 'stringio'
require_relative 'test_helper'

# How the client behaves with a slow answer, a slow reader, many files and large pictures.
class RuntimeTest < StubTest
  def test_the_time_limit_covers_the_whole_attempt
    stub.script << { status: 200, body: 'ok-image', type: 'image/webp', pause: 0.3 }
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    assert_code('NETWORK_ERROR') { client(timeout: 1, max_retries: 0).optimize('x'.b) }
    assert_operator Process.clock_gettime(Process::CLOCK_MONOTONIC) - started, :<, 2
  end

  def test_no_image_starts_while_the_caller_works_on_a_result
    client.process_many(Array.new(40) { 'x'.b }).each_with_index do |_result, index|
      break unless index.zero?

      sleep 0.5
      assert_operator stub.calls.size, :<=, 4
    end
  end

  def test_one_run_uses_as_many_connections_as_its_concurrency
    stub.keep_alive = true
    results = client.process_many(Array.new(60) { 'x'.b }).to_a
    assert results.all?(&:ok)
    assert_operator stub.connections, :<=, 6
  end

  def test_a_result_is_printed_without_the_picture
    result = Shrinkee::ImageResult.new(data: "\x00".b * 1_000_000, content_type: 'image/webp')
    file = Shrinkee::FileResult.new(id: 'a.jpg', ok: true, result: result)
    [result, file].each do |value|
      printed = StringIO.new
      PP.pp(value, printed)
      [value.inspect, value.to_s, printed.string].each { |text| assert_operator text.bytesize, :<, 400 }
      assert_includes value.inspect, '1000000 bytes'
    end
  end

  def test_a_frozen_binary_string_is_the_picture
    picture = "\x89PNG\x00".b.freeze
    client.optimize(picture)
    assert_equal picture, stub.form(0)['file']
  end

  def test_an_image_read_as_text_is_not_repeated_in_the_error
    text = ("\xFF".b * 100_000).force_encoding(Encoding::UTF_8).freeze
    error = assert_code('INVALID_REQUEST') { client.optimize(text) }
    assert_operator error.message.bytesize, :<, 200
    assert_empty stub.calls
  end
end
