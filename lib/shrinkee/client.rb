# frozen_string_literal: true

require_relative 'batch'
require_relative 'connection'
require_relative 'errors'
require_relative 'input'
require_relative 'job'
require_relative 'results'

module Shrinkee
  # The client of the Shrinkee API. It sends one image per request.
  #
  # A file is a path, a binary String (what File.binread returns), any IO, +[id, file]+,
  # or a Hash with one of +:file+, +:path+, +:bytes+ and +:io+, and optionally +:id+ and +:name+.
  class Client
    # +max_retries+ replaces the extra attempts: 2 for one image, 5 for each file of many.
    # The other settings are +base_url+, +timeout+ (seconds for one attempt) and +http+
    # (your own Net::HTTP; its requests are sent one at a time).
    def initialize(api_key, max_retries: nil, **settings)
      unless max_retries.nil? || (max_retries.is_a?(Integer) && !max_retries.negative?)
        raise ArgumentError, 'max_retries must be an integer >= 0'
      end

      @retries = max_retries || 2
      @retries_of_many = max_retries || 5
      @connection = Connection.new(api_key, **settings)
    end

    # Compresses an image or converts it (POST /v1/process). Returns an ImageResult.
    # Options: +format+, +quality+, +max_width+, +max_height+ and +idempotency_key+.
    def process(file, idempotency_key: nil, **options)
      send_image(Job.process('/v1/process', **options), file, idempotency_key)
    end

    # The same as #process, on POST /v1/optimize.
    def optimize(file, idempotency_key: nil, **options)
      send_image(Job.process('/v1/optimize', **options), file, idempotency_key)
    end

    # Resizes an image and never enlarges it (POST /v1/resize). Returns an ImageResult.
    # Options: +width+, +height+, +resize_mode+, +format+, +quality+ and +idempotency_key+.
    def resize(file, idempotency_key: nil, **options)
      send_image(Job.resize(**options), file, idempotency_key)
    end

    # Tells who the API key belongs to (GET /v1/whoami). Returns a Whoami. It is not retried.
    def whoami
      Whoami.from_response(@connection.get('/v1/whoami'))
    end

    # Optimizes or resizes many images, one request each, +concurrency+ (1 to 16) at a time.
    # Returns an Enumerator of FileResult in the order the images finish.
    # +operation+ is "optimize" (default) or "resize" and the options are those of that method.
    def process_many(files, operation: 'optimize', concurrency: 4, **options)
      concurrency ||= 4
      check_many!(files, concurrency)
      job = Job.for_operation(operation.to_s, **options)
      Enumerator.new do |results|
        @connection.with_pool do |connection|
          batch = Batch.new(files, concurrency) { |input, id| one_of_many(connection, job, input, id) }
          batch.each { |result| results << result }
        end
      end
    end

    private

    def check_many!(files, concurrency)
      unless concurrency.is_a?(Integer) && (1..16).cover?(concurrency)
        raise ApiError.invalid('concurrency must be an integer from 1 to 16')
      end
      return unless files.is_a?(String) || !files.respond_to?(:each)

      raise ApiError.invalid('process_many expects a list of files')
    end

    def send_image(job, file, idempotency_key)
      @connection.require_key!
      key = @connection.idempotency_key(idempotency_key)
      input = Input.wrap(file)
      @connection.post(job, input.read, input.name, key: key, retries: @retries)
    end

    def one_of_many(connection, job, input, id)
      connection.require_key!
      data = input.read(max_bytes: MAX_FILE_BYTES)
      key = connection.idempotency_key(nil)
      result = connection.post(job, data, input.name, key: key, retries: @retries_of_many)
      FileResult.new(id: id, ok: true, result: result, error: nil)
    rescue ApiError => e
      FileResult.new(id: id, ok: false, result: nil, error: e)
    rescue StandardError => e
      FileResult.new(id: id, ok: false, result: nil, error: ApiError.processing_failed(e))
    end
  end
end
