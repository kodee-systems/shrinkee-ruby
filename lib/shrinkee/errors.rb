# frozen_string_literal: true

require 'json'
require_relative 'limits'
require_relative 'retry_policy'

module Shrinkee
  # A call that failed, or one failed file of Client#process_many.
  class ApiError < StandardError
    # The error code, for example "HTTP_INVALID_IMAGE".
    attr_reader :code
    # The HTTP status, or 0 when no response arrived.
    attr_reader :status
    # The details of the error, as a Hash.
    attr_reader :details
    # The seconds the API asked to wait, or nil.
    attr_reader :retry_after
    # The ID of the request, or nil. Include it when you contact support.
    attr_reader :request_id

    # The caller reads each value by its name, so each is a keyword of its own.
    def initialize(message, code:, status:, details: {}, retry_after: nil, request_id: nil) # rubocop:disable Metrics/ParameterLists
      super(message)
      @code = code
      @status = status
      @details = details
      @retry_after = retry_after
      @request_id = request_id
    end

    # True when every other file of a run would fail in the same way.
    def fatal?
      code != 'ABORTED_AFTER_FATAL' && ([401, 402, 403].include?(status) || code == 'DAILY_CAP_REACHED')
    end

    # An input or an option that is refused before a request.
    def self.invalid(message)
      new(message, code: 'INVALID_REQUEST', status: 400)
    end

    # A file over the size limit, found before a request.
    def self.too_large(size)
      details = { 'limit_bytes' => MAX_FILE_BYTES, 'size_bytes' => size, 'local' => true }
      new('File exceeds 50 MiB', code: 'HTTP_LIMIT_EXCEEDED', status: 413, details: details)
    end

    # An unexpected exception on one file of many.
    def self.processing_failed(exception)
      new(exception.message, code: 'PROCESSING_FAILED', status: 0)
    end

    # A file that was not sent because of the fatal error +cause+.
    def self.aborted(cause)
      details = {
        'code' => cause.code, 'message' => cause.message, 'status' => cause.status,
        'details' => cause.details, 'requestId' => cause.request_id
      }
      new('Stopped after a fatal error', code: 'ABORTED_AFTER_FATAL', status: cause.status, details: details)
    end

    # The error of a response whose status is not 200.
    def self.from_response(response)
      status = response.code.to_i
      body = response.body.to_s
      error = error_object(body)
      new(error['message'] || describe(status, body), code: error['code'] || 'HTTP_ERROR', status: status,
                                                      details: details_of(error), **origin_of(response))
    end

    def self.details_of(error)
      error['details'].is_a?(Hash) ? error['details'] : {}
    end

    def self.origin_of(response)
      { retry_after: RetryPolicy.seconds(response['Retry-After']), request_id: response['X-Request-Id'] }
    end

    def self.error_object(body)
      payload = JSON.parse(body)
      error = payload['error'] if payload.is_a?(Hash)
      error.is_a?(Hash) ? error : {}
    rescue JSON::ParserError
      {}
    end

    # For an answer that is not the API's own JSON, such as a proxy page: its first words.
    def self.describe(status, body)
      text = body.byteslice(0, 2000).to_s.dup.force_encoding(Encoding::UTF_8).scrub('')
      words = text.gsub(/<[^>]*>/, ' ').split.join(' ')[0, 120]
      words.empty? ? "HTTP #{status}" : "HTTP #{status}: #{words}"
    end
    private_class_method :details_of, :origin_of, :error_object, :describe
  end
end
