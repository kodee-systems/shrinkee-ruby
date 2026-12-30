# frozen_string_literal: true

module Shrinkee
  # The connections of one run. A thread takes one, uses it alone and puts it back, so the next image reuses it.
  class Pool
    def initialize(&open)
      @open = open
      @idle = []
      @lock = Mutex.new
    end

    # Yields a connection. One whose request did not end normally is closed, not used again.
    def use
      http = @lock.synchronize { @idle.pop } || @open.call
      answered = false
      begin
        http.start unless http.started?
        response = yield http
        answered = true
        response
      ensure
        answered ? @lock.synchronize { @idle << http } : finish(http)
      end
    end

    def close
      @lock.synchronize { @idle.each { |http| finish(http) }.clear }
    end

    private

    def finish(http)
      http.finish if http.started?
    rescue IOError
      nil
    end
  end
end
