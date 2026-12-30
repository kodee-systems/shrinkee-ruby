# frozen_string_literal: true

require 'shrinkee'

client = Shrinkee::Client.new(ENV.fetch('SHRINKEE_API_KEY'))

result = client.optimize('logo.png')
if result.original_kept
  puts 'Already as small as it gets, not billed'
else
  File.binwrite('logo.png', result.data)
end
