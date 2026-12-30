# frozen_string_literal: true

require 'shrinkee'

client = Shrinkee::Client.new(ENV.fetch('SHRINKEE_API_KEY'))

client.optimize('photo.jpg', format: 'webp', idempotency_key: 'product-1042-main')
