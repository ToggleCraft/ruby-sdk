# Publishing to RubyGems

This guide explains how to publish the ToggleCraft Ruby SDK to RubyGems.org.

## Prerequisites

1. **RubyGems account**: Create an account at https://rubygems.org
2. **Authentication**: Login to RubyGems:
   ```bash
   gem signin
   ```
3. **Permissions**: Ensure you have push access to the `togglecraft` gem

## Publishing Process

### 1. Pre-publish Checklist

Before publishing, ensure everything is ready:

- [ ] All tests pass: `bundle exec rspec`
- [ ] No linting errors: `bundle exec rubocop`
- [ ] README.md is up to date
- [ ] CHANGELOG.md is updated with new version
- [ ] Version number is bumped in `lib/togglecraft/version.rb`
- [ ] All documentation is current
- [ ] Security vulnerabilities checked: `bundle audit`

### 2. Update Version Number

```ruby
# lib/togglecraft/version.rb
module ToggleCraft
  VERSION = "1.0.0"  # Update this
end
```

**Semantic Versioning:**
- **Patch** (0.1.0 → 0.1.1): Bug fixes, no API changes
- **Minor** (0.1.0 → 0.2.0): New features, backward compatible
- **Major** (0.1.0 → 1.0.0): Breaking changes

### 3. Update CHANGELOG

```markdown
# CHANGELOG.md

## [1.0.0] - 2024-01-15

### Added
- New feature X
- Support for Y

### Changed
- Improved performance of Z

### Fixed
- Bug in ABC

### Breaking Changes
- Removed deprecated method XYZ
```

### 4. Commit Changes

```bash
# Commit version bump
git add lib/togglecraft/version.rb CHANGELOG.md
git commit -m "Bump version to 1.0.0"

# Tag the release
git tag -a v1.0.0 -m "Release version 1.0.0"

# Push to GitHub
git push origin main
git push origin v1.0.0
```

### 5. Build the Gem

```bash
# Build gem file
gem build togglecraft.gemspec

# Output:
# Successfully built RubyGem
# Name: togglecraft
# Version: 1.0.0
# File: togglecraft-1.0.0.gem
```

### 6. Test the Gem Locally

```bash
# Install locally to test
gem install ./togglecraft-1.0.0.gem

# Test in IRB
irb
require 'togglecraft'
client = ToggleCraft::Client.new(sdk_key: 'test-key')
# ... test basic functionality
```

### 7. Publish to RubyGems

```bash
# Push to RubyGems
gem push togglecraft-1.0.0.gem

# Output:
# Pushing gem to https://rubygems.org...
# Successfully registered gem: togglecraft (1.0.0)
```

### 8. Verify Publication

```bash
# Check gem on RubyGems
gem list -r togglecraft

# View on web
open https://rubygems.org/gems/togglecraft
```

### 9. Test Installation

```bash
# Test installation from RubyGems
gem uninstall togglecraft
gem install togglecraft

# Verify version
gem list togglecraft

# Test in a new project
mkdir test-togglecraft
cd test-togglecraft
echo "gem 'togglecraft'" > Gemfile
bundle install
```

## Version Tags

### Publishing Pre-release Versions

For beta or alpha releases:

```ruby
# lib/togglecraft/version.rb
module ToggleCraft
  VERSION = "1.0.0.beta.1"
end
```

```bash
# Build and push
gem build togglecraft.gemspec
gem push togglecraft-1.0.0.beta.1.gem

# Users can install with:
gem install togglecraft --pre
# or in Gemfile:
gem 'togglecraft', '1.0.0.beta.1'
```

### Publishing Release Candidates

```ruby
# lib/togglecraft/version.rb
module ToggleCraft
  VERSION = "1.0.0.rc.1"
end
```

## What Gets Published

The `.gemspec` file controls what gets included:

```ruby
# togglecraft.gemspec
spec.files = Dir.glob(%w[
  lib/**/*.rb
  README.md
  LICENSE
  CHANGELOG.md
  SECURITY.md
])

spec.test_files = []  # Tests are not included
```

**Included:**
- `lib/` - All source files
- `README.md` - Documentation
- `LICENSE` - License file
- `CHANGELOG.md` - Change history
- `SECURITY.md` - Security policy

**Excluded:**
- `spec/` - Test files
- `examples/` - Example code
- `.github/` - GitHub workflows
- Development config files
- `.env`, `.env.example`
- `Gemfile.lock`

## Automated Publishing

### GitHub Actions

Create a workflow to automate publishing:

```yaml
# .github/workflows/publish.yml
name: Publish to RubyGems

on:
  release:
    types: [created]

jobs:
  publish:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v3

      - name: Set up Ruby
        uses: ruby/setup-ruby@v1
        with:
          ruby-version: 3.2
          bundler-cache: true

      - name: Run tests
        run: bundle exec rspec

      - name: Run linter
        run: bundle exec rubocop

      - name: Build gem
        run: gem build togglecraft.gemspec

      - name: Publish to RubyGems
        env:
          GEM_HOST_API_KEY: ${{ secrets.RUBYGEMS_API_KEY }}
        run: |
          mkdir -p ~/.gem
          cat << EOF > ~/.gem/credentials
          ---
          :rubygems_api_key: ${GEM_HOST_API_KEY}
          EOF
          chmod 0600 ~/.gem/credentials
          gem push togglecraft-*.gem
```

**Setup:**
1. Generate RubyGems API key at https://rubygems.org/profile/api_keys
2. Add as GitHub secret: `RUBYGEMS_API_KEY`
3. Create GitHub release to trigger workflow

## Rake Tasks

Add helper tasks to `Rakefile`:

```ruby
# Rakefile
require 'bundler/gem_tasks'
require 'rspec/core/rake_task'
require 'rubocop/rake_task'

RSpec::Core::RakeTask.new(:spec)
RuboCop::RakeTask.new

desc 'Run all pre-publish checks'
task :pre_publish do
  puts 'Running tests...'
  Rake::Task['spec'].invoke

  puts 'Running linter...'
  Rake::Task['rubocop'].invoke

  puts 'Checking for security issues...'
  system('bundle audit --update')

  puts 'All checks passed! ✓'
end

desc 'Build and install gem locally'
task :install_local do
  version = ToggleCraft::VERSION
  system("gem build togglecraft.gemspec")
  system("gem install togglecraft-#{version}.gem")
  puts "Installed togglecraft-#{version} locally ✓"
end

task default: [:spec, :rubocop]
```

**Usage:**
```bash
# Run all pre-publish checks
rake pre_publish

# Build and install locally
rake install_local

# Build gem (from bundler/gem_tasks)
rake build

# Release gem (from bundler/gem_tasks)
rake release
```

## Gem Signing (Optional)

Sign your gem for added security:

### 1. Generate signing certificate

```bash
# Generate private key
openssl genrsa -out gem-private_key.pem 2048

# Generate certificate
openssl req -new -x509 -key gem-private_key.pem -out gem-public_cert.pem -days 365

# Store securely
chmod 600 gem-private_key.pem
```

### 2. Update gemspec

```ruby
# togglecraft.gemspec
spec.cert_chain  = ['gem-public_cert.pem']
spec.signing_key = File.expand_path('~/.gem/gem-private_key.pem') if $PROGRAM_NAME =~ /gem\z/
```

### 3. Build and push signed gem

```bash
gem build togglecraft.gemspec
gem push togglecraft-1.0.0.gem
```

## Troubleshooting

### "There was a problem saving your gem"

**Cause:** Authentication issue or network error

**Solution:**
```bash
# Re-authenticate
gem signin

# Try again
gem push togglecraft-1.0.0.gem
```

### "Repushing of gem versions is not allowed"

**Cause:** Version already published

**Solution:**
```bash
# Bump version number
# Edit lib/togglecraft/version.rb
# Rebuild and publish
gem build togglecraft.gemspec
gem push togglecraft-1.0.1.gem
```

### "You do not have permission to push to this gem"

**Cause:** Not an owner of the gem

**Solution:**
Contact the gem owner to request access:
```bash
# Gem owner adds you
gem owner togglecraft --add your-email@example.com

# Verify
gem owner togglecraft
```

### Build fails with missing files

**Cause:** Files referenced in gemspec don't exist

**Solution:**
```bash
# Check which files will be included
gem build togglecraft.gemspec --verbose

# Verify files exist
ls -la lib/
```

## Yanking a Release

If you need to remove a published version:

```bash
# Yank a version (within 72 hours)
gem yank togglecraft -v 1.0.0

# Users can't install it anymore
gem install togglecraft -v 1.0.0
# ERROR: Could not find a valid gem
```

**Note:** Yanking is permanent after 72 hours. Consider deprecating instead:

```bash
# Deprecate a version
gem deprecate togglecraft -v 1.0.0 -m "Security issue, use 1.0.1+"
```

## Post-Publication Checklist

After publishing:

- [ ] Verify gem appears on https://rubygems.org/gems/togglecraft
- [ ] Test installation: `gem install togglecraft`
- [ ] Update documentation website (if any)
- [ ] Announce release (blog, Twitter, etc.)
- [ ] Monitor for issues in GitHub Issues
- [ ] Update any dependent projects

## Best Practices

1. **Always test locally** before publishing
2. **Use semantic versioning** consistently
3. **Keep CHANGELOG updated** for every release
4. **Tag releases in git** for traceability
5. **Run security checks** before every release
6. **Test installation** from RubyGems after publishing
7. **Announce major releases** to users
8. **Monitor for issues** after release

## Release Checklist Template

```markdown
## Release Checklist for v1.0.0

### Pre-release
- [ ] All tests passing (`bundle exec rspec`)
- [ ] No linting errors (`bundle exec rubocop`)
- [ ] Security audit clean (`bundle audit`)
- [ ] Version bumped in `lib/togglecraft/version.rb`
- [ ] CHANGELOG.md updated
- [ ] README.md updated (if needed)
- [ ] Documentation up to date

### Build & Test
- [ ] Gem builds successfully (`gem build togglecraft.gemspec`)
- [ ] Gem installs locally (`gem install ./togglecraft-1.0.0.gem`)
- [ ] Basic functionality tested in IRB
- [ ] Integration tested in sample app

### Publish
- [ ] Committed all changes
- [ ] Tagged release (`git tag -a v1.0.0`)
- [ ] Pushed to GitHub (`git push && git push --tags`)
- [ ] Published to RubyGems (`gem push togglecraft-1.0.0.gem`)

### Post-release
- [ ] Verified on RubyGems.org
- [ ] Tested installation from RubyGems
- [ ] Updated documentation site
- [ ] Announced release
- [ ] Monitoring for issues
```

## Contact

For publishing access or questions:
- **Email:** support@togglecraft.io
- **GitHub:** https://github.com/togglecraft/ruby-sdk/issues
