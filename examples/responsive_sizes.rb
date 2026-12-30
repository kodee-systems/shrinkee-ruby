# frozen_string_literal: true

require 'shrinkee'

client = Shrinkee::Client.new(ENV.fetch('SHRINKEE_API_KEY'))

[400, 800, 1600].each do |width|
  result = client.resize('photo.jpg', width: width, format: 'webp')
  File.binwrite("photo-#{width}.webp", result.data)
end
