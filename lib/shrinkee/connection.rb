# frozen_string_literal: true

require 'net/http'
require 'openssl'
require 'securerandom'
require 'timeout'
require 'uri'
require_relative 'errors'
require_relative 'multipart'
require_relative 'pool'
require_relative 'results'
require_relative 'retry_policy'
require_relative 'version'

module Shrinkee
  # Sends HTTP requests to the API with the key, and retries those that may succeed later.
  class Connection
    DEFAULT_BASE_URL = 'https://api.shrinkee.com'
    # One attempt took longer than the time limit.
    class AttemptTimeout < StandardError; end
    NETWORK_ERRORS = [
      IOError, SocketError, SystemCallError, OpenSSL::SSL::SSLError,
      Net::OpenTimeout, Net::ReadTimeout, Net::WriteTimeout, Net::HTTPBadResponse, AttemptTimeout
    ].freeze

    def initialize(api_key, base_url: DEFAULT_BASE_URL, timeout: 60, http: nil)
      key = api_key.to_s.strip
      # Held in a closure, so that inspect, pp and a dump of the object cannot show it.
      @api_key = -> { key }
      @base_url = base_url.to_s.sub(%r{/+\z}, '')
      @timeout = timeout
      @http = http
      @http_lock = Mutex.new
    end

    def require_key!
      return unless @api_key.call.empty?

      raise ApiError.new('API key is required', code: 'MISSING_API_KEY', status: 401)
    end

    # The caller's key after a length check, or a new one.
    def idempotency_key(key)
      key = key.to_s
      return SecureRandom.uuid if key.empty?
      return key if (8..128).cover?(key.length)

      raise ApiError.new('Idempotency-Key must be 8–128 characters', code: 'INVALID_IDEMPOTENCY_KEY', status: 400)
    end

    # One attempt of a GET request. Returns the response when its status is 200.
    def get(path)
      require_key!
      deliver(request(Net::HTTP::Get, path))
    end

    # Yields a connection whose requests share a Pool, for one run, and closes the pool at the end.
    def with_pool
      # A Net::HTTP object of the caller is the only connection there is.
      return yield self if @http

      pool = Pool.new { own_http(URI(@base_url)) }
      begin
        yield dup.pool!(pool)
      ensure
        pool.close
      end
    end

    # Sends an image and returns an ImageResult, after up to +retries+ extra attempts.
    def post(job, data, filename, key:, retries:)
      form = Multipart.new(data, filename, job.fields)
      attempt = 0
      begin
        ImageResult.from_response(deliver(post_request(job.path, form, key)))
      rescue ApiError => e
        raise unless attempt < retries && RetryPolicy.transient?(e)

        sleep(RetryPolicy.delay(e, attempt))
        attempt += 1
        retry
      end
    end

    protected

    def pool!(pool)
      @pool = pool
      self
    end

    private

    def request(type, path)
      request = type.new(URI("#{@base_url}#{path}"))
      request['Authorization'] = "Bearer #{@api_key.call}"
      request['User-Agent'] = "shrinkee-ruby/#{VERSION}"
      request
    end

    def post_request(path, form, key)
      request = request(Net::HTTP::Post, path)
      request['Idempotency-Key'] = key
      request['Content-Type'] = form.content_type
      request.body = form.body
      request
    end

    def deliver(request)
      response = transmit(request)
      check_length!(response)
      raise ApiError.from_response(response) unless response.code.to_i == 200

      response
    rescue *NETWORK_ERRORS => e
      raise ApiError.new(e.message, code: 'NETWORK_ERROR', status: 0)
    end

    def transmit(request)
      # A Net::HTTP object of the caller serves one request at a time.
      return @http_lock.synchronize { @http.request(request) } if @http

      # Net::HTTP limits each read and write, so an answer in small pieces would never reach its limit.
      Timeout.timeout(@timeout, AttemptTimeout, "No complete answer within #{@timeout} seconds") do
        next own_http(request.uri).request(request) unless @pool

        @pool.use { |http| http.request(request) }
      end
    end

    def own_http(uri)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == 'https'
      http.open_timeout = http.read_timeout = http.write_timeout = @timeout
      # Net::HTTP would repeat a GET by itself; only this class decides about retries.
      http.max_retries = 0
      http
    end

    def check_length!(response)
      expected = response['Content-Length']
      return unless expected && response['Content-Encoding'].to_s.empty?
      return if response.body.to_s.bytesize == expected.to_i

      raise IOError, 'The answer ended before its full length'
    end
  end
end
