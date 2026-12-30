# frozen_string_literal: true

# Calls the real API with your key. It is not part of the tests, and it is billed.
#
#   SHRINKEE_API_KEY=sk_live_... ruby -Ilib scripts/smoke.rb

require 'fileutils'
require 'shrinkee'
require 'tmpdir'

FIXTURE = File.expand_path('../fixtures/sample-400x300.png', __dir__)

# Width, height, size and type of a PNG answer.
def report(step, result)
  width, height = result.data.byteslice(16, 8).unpack('NN')
  puts "#{step} #{width}x#{height} #{result.data.bytesize} bytes #{result.content_type}"
end

def single_calls(client)
  puts "whoami workspace=#{client.whoami.workspace_name}"
  report('optimize', client.optimize(FIXTURE, format: 'png'))
  report('resize', client.resize(FIXTURE, width: 200, height: 150, resize_mode: 'fit', format: 'png'))
end

def many_calls(client, folder)
  paths = %w[a.png b.png c.png].map { |name| File.join(folder, name) }
  paths.each { |path| FileUtils.cp(FIXTURE, path) }
  client.process_many(paths, format: 'png').each do |item|
    raise item.error unless item.ok

    report("process_many #{File.basename(item.id)}", item.result)
  end
end

key = ENV.fetch('SHRINKEE_API_KEY', '').strip
abort('SHRINKEE_API_KEY is not set') if key.empty?

begin
  client = Shrinkee::Client.new(key)
  single_calls(client)
  Dir.mktmpdir('shrinkee-smoke-') { |folder| many_calls(client, folder) }
rescue Shrinkee::ApiError => e
  abort("#{e.code}: #{e.message}")
end
