# frozen_string_literal: true

require_relative 'lib/shrinkee/version'

Gem::Specification.new do |spec|
  spec.name = 'shrinkee'
  spec.version = Shrinkee::VERSION
  spec.authors = ['Kodee s. r. o.']
  spec.email = ['info@shrinkee.com']
  spec.summary = 'Official Ruby SDK for the Shrinkee image API. Compress, convert, and resize images.'
  spec.description = "#{spec.summary} WebP, AVIF, JPEG, PNG, and JPEG XL."
  spec.homepage = 'https://shrinkee.com/docs/sdk/ruby'
  spec.license = 'MIT'
  spec.required_ruby_version = '>= 3.3.0'
  spec.metadata = {
    'homepage_uri' => 'https://shrinkee.com/docs/sdk/ruby',
    'documentation_uri' => 'https://shrinkee.com/docs',
    'source_code_uri' => 'https://github.com/kodee-systems/shrinkee-ruby',
    'bug_tracker_uri' => 'https://github.com/kodee-systems/shrinkee-ruby/issues',
    'rubygems_mfa_required' => 'true'
  }
  spec.files = Dir['lib/**/*.rb', 'README.md', 'LICENSE', 'fixtures/sample-400x300.png', 'scripts/smoke.rb']
  spec.require_paths = ['lib']
end
