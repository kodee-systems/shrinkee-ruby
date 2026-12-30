# frozen_string_literal: true

require 'test_helper'
require 'stringio'
require 'tempfile'

class InputsTest < StubTest
  def test_a_string_is_a_path_and_a_binary_string_is_the_picture
    assert_code('INVALID_REQUEST') { client.process('no/such/photo.jpg') }
    assert_empty stub.calls
    client.process("PNG/with/slashes\0and a zero byte".b)
    assert_equal 1, stub.calls.size
  end

  def test_an_empty_input_is_refused_before_a_request
    Tempfile.create do |empty|
      [''.b, StringIO.new, empty.path, nil].each do |file|
        assert_code('INVALID_REQUEST') { client.optimize(file) }
      end
    end
    assert_empty stub.calls
  end

  def test_a_missing_file_among_many_is_an_invalid_request
    results = client.process_many(['no/such.png', 'x'.b], concurrency: 1).to_a
    failed = results.reject(&:ok)
    assert_equal(['INVALID_REQUEST'], failed.map { |item| item.error.code })
    assert_equal 1, stub.calls.size
  end

  def test_an_io_that_cannot_be_read
    closed = StringIO.new('x').tap(&:close_read)
    assert_code('INVALID_REQUEST') { client.optimize(closed) }
  end

  def test_a_quote_or_a_line_break_in_a_name_is_escaped
    client.optimize({ bytes: 'x'.b, name: "a\"b\r\né.png" })
    assert_includes stub.calls[0].body, 'filename="a%22b%0D%0Aé.png"'.b
  end

  def test_a_wrong_key_of_a_file_is_refused
    [{ byte: 'x'.b }, { bytes: 'x'.b, path: 'a.png' }, ['id']].each do |file|
      assert_code('INVALID_REQUEST') { client.optimize(file) }
    end
    assert_empty stub.calls
  end

  def test_a_misspelled_option_is_refused
    assert_raises(ArgumentError) { client.optimize('x'.b, qualty: 50) }
    assert_raises(ArgumentError) { client.resize('x'.b, widht: 5) }
    assert_raises(ArgumentError) { client(timout: 5) }
    assert_empty stub.calls
  end

  def test_process_many_refuses_an_option_it_does_not_take
    assert_raises(ArgumentError) { client.process_many(['x'.b], qualty: 50) }
    assert_raises(ArgumentError) { client.process_many(['x'.b], width: 5) }
    assert_empty stub.calls
  end
end
