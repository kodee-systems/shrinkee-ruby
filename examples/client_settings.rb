# frozen_string_literal: true

require 'shrinkee'

client = Shrinkee::Client.new(
  ENV.fetch('SHRINKEE_API_KEY'),
  timeout: 60, # seconds for one attempt
  max_retries: 2 # extra attempts; without it process_many uses 5
)

puts client.whoami.workspace_name
