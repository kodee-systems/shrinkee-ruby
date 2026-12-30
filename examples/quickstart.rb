# frozen_string_literal: true

require 'shrinkee'

client = Shrinkee::Client.new(ENV.fetch('SHRINKEE_API_KEY'))

result = client.optimize('photo.jpg', format: 'webp')
File.binwrite('photo.webp', result.data)

puts "photo.jpg #{File.size('photo.jpg')} bytes -> photo.webp #{result.data.bytesize} bytes"
