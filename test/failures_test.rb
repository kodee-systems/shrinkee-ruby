# frozen_string_literal: true

require 'test_helper'
require 'openssl'

class FailuresTest < StubTest
  # An HTTP object of the caller that fails, or notes how many requests it serves at once.
  class FakeHttp
    attr_reader :most_at_once

    def initialize(failure = nil)
      @failure = failure
      @at_once = @most_at_once = 0
    end

    def request(_request)
      raise @failure if @failure

      @most_at_once = [@most_at_once, @at_once += 1].max
      sleep(0.05)
      @at_once -= 1
      raise IOError, 'closed'
    end
  end

  def test_the_error_of_the_api
    body = JSON.generate(error: { code: 'HTTP_INVALID_IMAGE', message: 'not an image', details: { reason: 'header' } })
    stub.script << { status: 422, body: body }
    error = assert_code('HTTP_INVALID_IMAGE') { client.process('img'.b) }
    assert_equal ['not an image', 422, 'req_test'], [error.message, error.status, error.request_id]
    assert_equal 'header', error.details['reason']
  end

  def test_a_foreign_json_answer_is_still_an_api_error
    ['[]', '"blocked"'].each do |body|
      stub.script << { status: 403, body: body }
      assert_equal 403, assert_code('HTTP_ERROR') { client.process('img'.b) }.status
    end
  end

  def test_whoami_refuses_an_answer_that_is_not_an_object
    stub.script << { status: 200, body: '[]' }
    assert_code('INVALID_RESPONSE') { client.whoami }
  end

  def test_whoami_without_a_network
    stub.close
    assert_code('NETWORK_ERROR') { client.whoami }
  end

  def test_a_tls_failure_is_a_network_error
    http = FakeHttp.new(OpenSSL::SSL::SSLError.new('bad certificate'))
    assert_code('NETWORK_ERROR') { client(http: http, max_retries: 0).optimize('img'.b) }
  end

  def test_a_timeout_of_the_caller_is_not_retried
    http = FakeHttp.new(Timeout::Error.new('the caller gave up'))
    assert_raises(Timeout::Error) { client(http: http).optimize('img'.b) }
  end

  def test_an_http_object_of_the_caller_serves_one_request_at_a_time
    http = FakeHttp.new
    client(http: http, max_retries: 0).process_many(Array.new(4, 'x'.b)).to_a
    assert_equal 1, http.most_at_once
  end
end
