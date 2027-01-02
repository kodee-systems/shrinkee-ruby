# frozen_string_literal: true

require 'shrinkee'

client = Shrinkee::Client.new(ENV.fetch('SHRINKEE_API_KEY'))

begin
  client.optimize('photo.jpg', format: 'webp')
rescue Shrinkee::ApiError => e
  if e.status == 402
    warn 'API billing or a card is needed: https://shrinkee.com/dashboard/billing'
  else
    warn "#{e.status} #{e.code}: #{e.message} (request #{e.request_id})"
  end
end
