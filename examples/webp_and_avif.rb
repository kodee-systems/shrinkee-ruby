# frozen_string_literal: true

require 'shrinkee'

client = Shrinkee::Client.new(ENV.fetch('SHRINKEE_API_KEY'))

%w[webp avif].each do |format|
  result = client.optimize('photo.jpg', format: format)
  File.binwrite("photo.#{format}", result.data)
end
