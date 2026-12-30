# frozen_string_literal: true

require 'fileutils'
require 'shrinkee'

client = Shrinkee::Client.new(ENV.fetch('SHRINKEE_API_KEY'))

files = Dir['photos/*'].select { |path| File.file?(path) }
FileUtils.mkdir_p('optimized')

client.process_many(files, format: 'webp', quality: 80, concurrency: 8).each do |item|
  if item.ok
    File.binwrite("optimized/#{File.basename(item.id, '.*')}.webp", item.result.data)
  else
    warn "#{item.id}: #{item.error.code} #{item.error.message}"
  end
end
