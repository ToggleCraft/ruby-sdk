# Troubleshooting Guide

Solutions to common issues when using the ToggleCraft Ruby SDK.

## Table of Contents

- [Connection Issues](#connection-issues)
- [Flags Not Loading](#flags-not-loading)
- [Rails Integration Issues](#rails-integration-issues)
- [Thread Safety Issues](#thread-safety-issues)
- [Performance Issues](#performance-issues)
- [Error Messages](#error-messages)

---

## Connection Issues

### Client won't connect

**Symptoms:**
- `client.connect` hangs or times out
- No flags are received
- `client.ready?` returns `false`

**Solutions:**

#### 1. Verify SDK key

```ruby
# Check your SDK key is correct
client = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY']  # Should start with 'tc_'
)

# Verify it's set
puts "SDK Key: #{ENV['TOGGLECRAFT_SDK_KEY']}"
```

Get your SDK key from the ToggleCraft dashboard under Settings → SDK Keys.

#### 2. Check network/firewall

Ensure your network allows connections to `sse.togglecraft.io`:

```bash
# Test connection
curl https://sse.togglecraft.io/health

# Check DNS resolution
nslookup sse.togglecraft.io

# Test with Ruby
require 'net/http'
uri = URI('https://sse.togglecraft.io/health')
response = Net::HTTP.get_response(uri)
puts response.code
```

#### 3. Verify gem installation

```bash
# Check gem is installed
gem list togglecraft

# Verify dependencies
bundle check

# Reinstall if needed
bundle install
```

#### 4. Enable debug mode

```ruby
client = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  debug: true,  # Enable detailed logging
  logger: Logger.new(STDOUT)
)
```

Check logs for error messages.

#### 5. Check Ruby version

```bash
ruby -v
# Should be 3.0 or higher
```

The SDK requires Ruby 3.0+.

### Connection keeps dropping

**Symptoms:**
- Frequent `:disconnected` events
- Reconnection attempts failing

**Solutions:**

#### 1. Check network stability

```ruby
client.on(:disconnected) do
  puts 'Disconnected - check network'
end

client.on(:reconnecting) do
  puts 'Attempting to reconnect...'
end

client.on(:ready) do
  puts 'Successfully reconnected'
end
```

#### 2. Adjust reconnection settings

```ruby
client = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  reconnect_interval: 2,        # Start with 2 seconds
  max_reconnect_interval: 60,   # Max 60 seconds
  max_reconnect_attempts: 20    # More attempts before slow mode
)
```

#### 3. Check for rate limiting

If you see errors about too many requests:

```ruby
# Reduce reconnection frequency
client = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  reconnect_interval: 5,        # Slower reconnection
  max_reconnect_interval: 120   # Even slower max
)
```

#### 4. Verify SSL/TLS

```ruby
# Test SSL connection
require 'openssl'
require 'net/http'

uri = URI('https://sse.togglecraft.io')
http = Net::HTTP.new(uri.host, uri.port)
http.use_ssl = true
http.verify_mode = OpenSSL::SSL::VERIFY_PEER

begin
  http.start { |h| h.get('/') }
  puts 'SSL connection successful'
rescue OpenSSL::SSL::SSLError => e
  puts "SSL error: #{e.message}"
end
```

### SSL Certificate Errors

**Symptoms:**
- `SSL_connect returned=1 errno=0` errors
- Certificate verification failed

**Solutions:**

#### 1. Update CA certificates

```bash
# Ubuntu/Debian
sudo apt-get update
sudo apt-get install --reinstall ca-certificates

# CentOS/RHEL
sudo yum reinstall ca-certificates

# macOS
brew install openssl
```

#### 2. Temporarily disable SSL verification (NOT FOR PRODUCTION)

```ruby
# ONLY for debugging - DO NOT USE IN PRODUCTION
client = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  verify_ssl: false  # Disable SSL verification
)
```

---

## Flags Not Loading

### Flags are empty

**Symptoms:**
- `client.all_flag_keys` returns `[]`
- All evaluations return default values
- `client.ready?` returns `true` but no flags

**Solutions:**

#### 1. Verify project/environment

Make sure your SDK key matches the correct project and environment:

- Development keys start with `tc_dev_`
- Staging keys start with `tc_stg_`
- Production keys start with `tc_live_`

```ruby
# Check which environment your key is for
sdk_key = ENV['TOGGLECRAFT_SDK_KEY']
case sdk_key
when /^tc_dev_/
  puts 'Development environment'
when /^tc_stg_/
  puts 'Staging environment'
when /^tc_live_/
  puts 'Production environment'
else
  puts 'Unknown environment!'
end
```

#### 2. Check if flags exist

Log into the ToggleCraft dashboard and verify:
- Project has flags configured
- Flags are enabled for the environment
- SDK key has access to the project

#### 3. Wait for ready state

```ruby
# Don't evaluate immediately
client = ToggleCraft::Client.new(sdk_key: ENV['TOGGLECRAFT_SDK_KEY'])
client.connect

# Wait for flags to load
client.wait_for_ready(timeout: 10)

# Now flags should be loaded
puts "Flag count: #{client.all_flag_keys.length}"
puts "Flags: #{client.all_flag_keys.join(', ')}"
```

#### 4. Check for connection errors

```ruby
client.on(:error) do |error|
  puts "Connection error: #{error.message}"
  puts error.backtrace.join("\n")
end

client.on(:ready) do
  puts "Connected! Flags: #{client.all_flag_keys.length}"
end
```

### Flags not updating in real-time

**Symptoms:**
- Flag changes in dashboard don't reflect in app
- `:flags_updated` event not firing

**Solutions:**

#### 1. Verify SSE connection

```ruby
puts "Connected: #{client.connected?}"
puts "Ready: #{client.ready?}"

client.on(:disconnected) do
  puts 'SSE connection lost!'
end
```

#### 2. Check cache settings

```ruby
# Reduce cache TTL for testing
client = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  enable_cache: true,
  cache_ttl: 60  # 1 minute for testing
)
```

#### 3. Listen for updates

```ruby
client.on(:flags_updated) do |flags|
  puts "Flags updated at #{Time.now}"
  puts "Updated flags: #{flags.keys.join(', ')}"

  # Refresh UI or re-evaluate
  broadcast_flag_update(flags)
end
```

#### 4. Clear cache manually

```ruby
# Force cache clear (for testing only)
client.instance_variable_get(:@cache).clear if client.instance_variable_defined?(:@cache)
```

---

## Rails Integration Issues

### Client not initialized

**Symptoms:**
- `undefined method 'enabled?' for nil:NilClass`
- Application can't find ToggleCraft client

**Solutions:**

#### 1. Verify initializer runs

```ruby
# config/initializers/togglecraft.rb
Rails.application.config.togglecraft = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  logger: Rails.logger,
  debug: Rails.env.development?
)

Rails.application.config.togglecraft.connect

puts "ToggleCraft initialized with #{Rails.application.config.togglecraft.all_flag_keys.length} flags"
```

#### 2. Check initializer load order

If initializer depends on other config, adjust load order:

```ruby
# config/initializers/01_togglecraft.rb  # Loads first
Rails.application.config.togglecraft = ToggleCraft::Client.new(...)
```

#### 3. Handle initialization errors

```ruby
# config/initializers/togglecraft.rb
begin
  Rails.application.config.togglecraft = ToggleCraft::Client.new(
    sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
    logger: Rails.logger
  )

  Rails.application.config.togglecraft.connect
rescue StandardError => e
  Rails.logger.error "Failed to initialize ToggleCraft: #{e.message}"

  # Provide a null object to prevent errors
  Rails.application.config.togglecraft = NullToggleCraftClient.new
end
```

### Puma worker issues

**Symptoms:**
- Connection works in single-process mode but fails with workers
- Multiple connections created (memory leak)

**Solutions:**

#### 1. Use connection pooling

```ruby
# config/initializers/togglecraft.rb
Rails.application.config.togglecraft = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  share_connection: true  # Share connection across threads
)
```

#### 2. Handle worker forking

```ruby
# config/puma.rb
on_worker_boot do
  # Reconnect after fork
  if defined?(Rails.application.config.togglecraft)
    Rails.application.config.togglecraft.reconnect
  end
end

on_worker_shutdown do
  # Clean up before shutdown
  if defined?(Rails.application.config.togglecraft)
    Rails.application.config.togglecraft.destroy
  end
end
```

### Missing environment variable

**Symptoms:**
- Error about missing SDK key
- `nil` SDK key error

**Solutions:**

#### 1. Use dotenv in development

```ruby
# Gemfile
gem 'dotenv-rails', groups: [:development, :test]

# .env (add to .gitignore!)
TOGGLECRAFT_SDK_KEY=tc_dev_abc123...

# config/initializers/togglecraft.rb
Rails.application.config.togglecraft = ToggleCraft::Client.new(
  sdk_key: ENV.fetch('TOGGLECRAFT_SDK_KEY')  # Raises if missing
)
```

#### 2. Use Rails encrypted credentials

```bash
# Edit credentials
EDITOR=vim rails credentials:edit

# Add:
# togglecraft:
#   sdk_key: tc_live_abc123...

# config/initializers/togglecraft.rb
sdk_key = Rails.application.credentials.dig(:togglecraft, :sdk_key)
raise 'ToggleCraft SDK key not configured' unless sdk_key

Rails.application.config.togglecraft = ToggleCraft::Client.new(sdk_key: sdk_key)
```

---

## Thread Safety Issues

### Race conditions in tests

**Symptoms:**
- Tests pass individually but fail when run together
- Intermittent test failures

**Solutions:**

#### 1. Clean up between tests

```ruby
# spec/spec_helper.rb
RSpec.configure do |config|
  config.after(:each) do
    # Clear connection pool between tests
    ToggleCraft::ConnectionPool.clear(force: true)
  end
end
```

#### 2. Use isolated clients in tests

```ruby
# Don't share clients across tests
RSpec.describe MyFeature do
  let(:client) do
    ToggleCraft::Client.new(
      sdk_key: 'test-key',
      share_connection: false  # Isolated connection
    )
  end

  after do
    client.destroy
  end
end
```

### Deadlocks with Sidekiq

**Symptoms:**
- Jobs hang indefinitely
- Thread deadlock detected

**Solutions:**

#### 1. Don't block in event handlers

```ruby
# ❌ BAD - Blocks worker thread
client.on(:flags_updated) do |flags|
  sleep 10  # Blocks!
  process_flags(flags)
end

# ✅ GOOD - Process asynchronously
client.on(:flags_updated) do |flags|
  ProcessFlagsWorker.perform_async(flags.to_json)
end
```

#### 2. Use separate client per worker

```ruby
class MyWorker
  include Sidekiq::Worker

  def perform(user_id)
    # Each worker instance gets its own client
    client = togglecraft_client
    client.connect unless client.connected?

    if client.enabled?('feature', user: { id: user_id })
      # ...
    end
  end

  private

  def togglecraft_client
    @client ||= ToggleCraft::Client.new(
      sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
      share_connection: true
    )
  end
end
```

---

## Performance Issues

### Slow flag evaluations

**Symptoms:**
- Evaluations taking > 10ms
- Request timeouts

**Solutions:**

#### 1. Profile evaluations

```ruby
require 'benchmark'

time = Benchmark.realtime do
  1000.times do
    client.enabled?('feature', user: { id: '123' })
  end
end

avg_time = (time / 1000) * 1000  # Convert to ms
puts "Average evaluation time: #{avg_time.round(2)}ms"

# Should be < 1ms
```

#### 2. Check for large contexts

```ruby
# ❌ BAD - Huge context
context = current_user.as_json  # Too much data!

# ✅ GOOD - Minimal context
context = {
  user: {
    id: current_user.id,
    plan: current_user.plan
  }
}
```

#### 3. Enable caching

```ruby
client = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  enable_cache: true,  # Should be enabled (default)
  cache_ttl: 300
)
```

### Memory leaks

**Symptoms:**
- Memory usage grows over time
- `NoMemoryError` after running for days

**Solutions:**

#### 1. Ensure cleanup on shutdown

```ruby
# config/initializers/togglecraft.rb
at_exit do
  if defined?(Rails.application.config.togglecraft)
    Rails.application.config.togglecraft.destroy
  end
end
```

#### 2. Check for listener leaks

```ruby
# ❌ BAD - Creates new listener on each request
def show
  togglecraft.on(:flags_updated) do |flags|
    # This listener is never removed!
  end
end

# ✅ GOOD - Register listener once
# config/initializers/togglecraft.rb
Rails.application.config.togglecraft.on(:flags_updated) do |flags|
  # Global listener, registered once
end
```

#### 3. Monitor connection pool

```ruby
# Check for leaked connections
stats = ToggleCraft::ConnectionPool.stats
puts "Connections: #{stats[:connection_count]}"
puts "Clients: #{stats[:client_count]}"

# Should match expected number of clients
```

### High CPU usage

**Symptoms:**
- Ruby process using 100% CPU
- Slow response times

**Solutions:**

#### 1. Check rollout stage polling

```ruby
# Reduce polling frequency
client = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  rollout_stage_check_interval: 300  # Check every 5 minutes
)
```

#### 2. Profile with Ruby profiler

```ruby
require 'ruby-prof'

RubyProf.start

# Your code here
1000.times { client.enabled?('feature', user: { id: '123' }) }

result = RubyProf.stop

printer = RubyProf::FlatPrinter.new(result)
printer.print(STDOUT)
```

---

## Error Messages

### "SDK key is required"

**Cause:** No SDK key provided

**Solution:**
```ruby
# Ensure SDK key is set
client = ToggleCraft::Client.new(
  sdk_key: ENV.fetch('TOGGLECRAFT_SDK_KEY')
)
```

### "Connection timed out"

**Cause:** Can't reach SSE server

**Solution:**
```bash
# Check firewall allows HTTPS to sse.togglecraft.io
curl -v https://sse.togglecraft.io/health

# Check DNS
nslookup sse.togglecraft.io

# Try with different network
```

### "SSL verification failed"

**Cause:** CA certificates outdated

**Solution:**
```bash
# Update CA certificates
sudo apt-get install --reinstall ca-certificates  # Ubuntu/Debian
sudo yum reinstall ca-certificates  # CentOS/RHEL
```

### "Too many connections"

**Cause:** Connection pool exhausted or too many clients

**Solution:**
```ruby
# Enable connection pooling
client = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  share_connection: true  # Reuse connections
)

# Or clean up old connections
ToggleCraft::ConnectionPool.clear(force: true)
```

### "Concurrent::Map full"

**Cause:** Too many flags or evaluation cache entries

**Solution:**
```ruby
# Reduce cache TTL
client = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  cache_ttl: 60  # Shorter TTL
)

# Or disable evaluation caching
# (not recommended, contact support)
```

### "Thread deadlock detected"

**Cause:** Blocking operations in event handlers

**Solution:**
```ruby
# Don't block in event handlers
client.on(:flags_updated) do |flags|
  # ❌ Don't do this
  # sleep 10
  # expensive_operation

  # ✅ Do this
  ProcessFlagsJob.perform_async(flags.to_json)
end
```

---

## Debugging Tips

### Enable verbose logging

```ruby
logger = Logger.new(STDOUT)
logger.level = Logger::DEBUG

client = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  debug: true,
  logger: logger
)
```

### Check SDK version

```ruby
puts "ToggleCraft version: #{ToggleCraft::VERSION}"

# Update if needed
bundle update togglecraft
```

### Test connection manually

```ruby
require 'togglecraft'

client = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  debug: true
)

client.on(:ready) { puts 'READY!' }
client.on(:error) { |e| puts "ERROR: #{e}" }

client.connect
sleep 5

puts "Connected: #{client.connected?}"
puts "Ready: #{client.ready?}"
puts "Flags: #{client.all_flag_keys.join(', ')}"
```

### Inspect internal state

```ruby
# For debugging only - internal APIs may change
puts "Current version: #{client.instance_variable_get(:@current_version).value}"
puts "Connection state: #{client.instance_variable_get(:@connection)}"
puts "Cache keys: #{client.instance_variable_get(:@cache)&.keys}"
```

---

## Getting Help

If you're still stuck:

1. **Check logs** - Enable debug mode and review output
2. **GitHub Issues** - Search existing issues: https://github.com/togglecraft/ruby-sdk/issues
3. **Contact Support** - Email support@togglecraft.io with:
   - Ruby version (`ruby -v`)
   - Gem version (`bundle list | grep togglecraft`)
   - Error messages and stack traces
   - Reproduction steps
   - Debug logs (with SDK key redacted)

## Common Environment-Specific Issues

### Docker

```dockerfile
# Ensure CA certificates are installed
FROM ruby:3.2
RUN apt-get update && apt-get install -y ca-certificates
```

### Kubernetes

```yaml
# Ensure environment variable is set
env:
  - name: TOGGLECRAFT_SDK_KEY
    valueFrom:
      secretKeyRef:
        name: togglecraft-secret
        key: sdk-key
```

### Heroku

```bash
# Set config var
heroku config:set TOGGLECRAFT_SDK_KEY=tc_live_abc123...

# Verify
heroku config:get TOGGLECRAFT_SDK_KEY
```
