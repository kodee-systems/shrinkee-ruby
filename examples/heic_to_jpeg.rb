# frozen_string_literal: true

require 'shrinkee'

client = Shrinkee::Client.new(ENV.fetch('SHRINKEE_API_KEY'))

result = client.optimize('IMG_0042.heic', format: 'jpeg', quality: 80)
File.binwrite('IMG_0042.jpg', result.data)
