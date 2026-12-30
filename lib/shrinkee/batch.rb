# frozen_string_literal: true

require_relative 'errors'
require_relative 'input'
require_relative 'results'

module Shrinkee
  # One run of Client#process_many. The list is read only to fill free places.
  class Batch
    # +send_file+ takes an Input and its ID and returns a FileResult.
    def initialize(files, concurrency, &send_file)
      @files = files.to_enum(:each)
      @concurrency = concurrency
      @send_file = send_file
      @running = []
      @finished = Queue.new
      @position = 0
    end

    # Yields each result as soon as it is ready.
    def each
      fill
      until @running.empty?
        yield next_result
        fill
      end
      while @fatal && (_, id = take)
        yield FileResult.new(id: id, ok: false, result: nil, error: ApiError.aborted(@fatal))
      end
    ensure
      # A caller that stops early, or a timeout, ends the requests that are still running.
      @running.each(&:kill).each(&:join)
    end

    private

    def fill
      while @fatal.nil? && @running.size < @concurrency && (entry = take)
        @running << Thread.new(*entry) do |input, id|
          @finished << [Thread.current, @send_file.call(input, id)]
        end
      end
    end

    # The next file and its ID, or nil at the end of the list.
    def take
      return if @exhausted

      input = Input.wrap(@files.next)
      id = input.id(@position)
      @position += 1
      [input, id]
    rescue StopIteration
      @exhausted = true
      nil
    end

    def next_result
      thread, result = @finished.pop
      @running.delete(thread)
      @fatal ||= result.error if result.error&.fatal?
      result
    end
  end
end
