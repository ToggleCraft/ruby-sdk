# frozen_string_literal: true

require_relative 'lib/togglecraft/version'

Gem::Specification.new do |spec|
  spec.name          = 'togglecraft'
  spec.version       = ToggleCraft::VERSION
  spec.authors       = ['ToggleCraft']
  spec.email         = ['support@togglecraft.io']

  spec.summary       = 'Ruby SDK for ToggleCraft feature flag management'
  spec.description   = 'Real-time feature flags with SSE streaming, local evaluation, and smart caching'
  spec.homepage      = 'https://github.com/togglecraft/ruby-sdk'
  spec.license       = 'MIT'
  spec.required_ruby_version = '>= 3.0.0'

  spec.metadata['homepage_uri'] = spec.homepage
  spec.metadata['source_code_uri'] = spec.homepage
  spec.metadata['changelog_uri'] = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata['rubygems_mfa_required'] = 'true'

  spec.files = Dir.glob('{lib,spec}/**/*') + %w[README.md LICENSE CHANGELOG.md]
  spec.require_paths = ['lib']

  # Runtime dependencies
  spec.add_dependency 'concurrent-ruby', '~> 1.2'
  spec.add_dependency 'http', '~> 5.0'

  # Development dependencies
  spec.add_development_dependency 'rspec', '~> 3.12'
  spec.add_development_dependency 'rubocop', '~> 1.59'
  spec.add_development_dependency 'simplecov', '~> 0.22'
  spec.add_development_dependency 'webmock', '~> 3.19'
end
