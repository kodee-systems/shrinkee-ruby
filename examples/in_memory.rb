# frozen_string_literal: true

require 'shrinkee'

client = Shrinkee::Client.new(ENV.fetch('SHRINKEE_API_KEY'))

data = File.binread('photo.jpg') # or any IO: File.open, StringIO, ...
result = client.optimize(data, format: 'webp')

result.data # binary String
result.content_type # "image/webp"

puts "#{result.data.bytesize} #{result.content_type}"
