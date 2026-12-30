# frozen_string_literal: true

require 'shrinkee'

client = Shrinkee::Client.new(ENV.fetch('SHRINKEE_API_KEY'))

result = client.resize('photo.jpg', width: 400, height: 400, format: 'webp')
File.binwrite('thumb.webp', result.data)
