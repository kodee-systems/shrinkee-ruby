# frozen_string_literal: true

module Shrinkee
  # The largest file the API takes: 50 MiB.
  MAX_FILE_BYTES = 50 * 1024 * 1024
  # The largest picture in pixels, width times height.
  MAX_PIXELS = 2048 * 65_536 / 4
  # The longest side in pixels.
  MAX_DIMENSION = 16_384
  # The quality the API uses when none is given.
  DEFAULT_QUALITY = 75
end
