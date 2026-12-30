# frozen_string_literal: true

require 'time'

module Shrinkee
  # Which failures are worth another attempt, and after how long.
  module RetryPolicy
    def self.transient?(error)
      return true if error.code == 'NETWORK_ERROR'
      # The daily cap lifts at the next UTC day: waiting for it inside a call is pointless.
      return false if error.code == 'DAILY_CAP_REACHED'

      [429, 503].include?(error.status)
    end

    def self.delay(error, attempt)
      error.retry_after || (0.2 * (2**attempt))
    end

    # A Retry-After header as seconds from now, whether it holds a number of seconds or an HTTP date.
    def self.seconds(header)
      return if header.nil?
      return header.to_f if header.match?(/\A\d+\z/)

      [Time.httpdate(header) - Time.now, 0.0].max
    rescue ArgumentError
      nil
    end
  end
end
