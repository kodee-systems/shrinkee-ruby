# frozen_string_literal: true

require 'shrinkee'

client = Shrinkee::Client.new(ENV.fetch('SHRINKEE_API_KEY'), timeout: 20) # seconds, one attempt

result = client.optimize('photo.jpg', format: 'webp')
File.binwrite('photo.webp', result.data)
