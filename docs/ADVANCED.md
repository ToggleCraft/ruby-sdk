# Advanced Features

This guide covers advanced features and configuration options for power users.

## Table of Contents

- [Advanced Configuration](#advanced-configuration)
- [Connection Pooling](#connection-pooling)
- [Hybrid Reconnection Strategy](#hybrid-reconnection-strategy)
- [Rollout Stage Polling](#rollout-stage-polling)
- [Custom Cache Adapters](#custom-cache-adapters)
- [Thread Safety Deep Dive](#thread-safety-deep-dive)
- [Server Configuration](#server-configuration)
- [Performance Optimization](#performance-optimization)

---

## Advanced Configuration

### Full Configuration Reference

```ruby
client = ToggleCraft::Client.new(
  # ===== Required =====
  sdk_key: 'your-sdk-key',

  # ===== Caching =====
  enable_cache: true,                     # Enable/disable caching
  cache_adapter: :memory,                 # :memory or :redis
  cache_ttl: 300,                         # Cache time-to-live in seconds (5 minutes)

  # ===== Reconnection =====
  reconnect_interval: 1,                  # Initial reconnect interval in seconds
  max_reconnect_interval: 30,             # Max interval during exponential backoff (30 seconds)
  max_reconnect_attempts: 10,             # Fast attempts before switching to slow mode
  slow_reconnect_interval: 60,            # Slow reconnection interval (60 seconds)

  # ===== Connection Pooling =====
  share_connection: true,                 # Share SSE connections between instances
  connection_pool_key: nil,               # Custom pool key (advanced)

  # ===== Rollout Stage Polling =====
  enable_rollout_stage_polling: true,     # Enable automatic stage detection
  rollout_stage_check_interval: 60,       # Check interval in seconds
  fetch_jitter: 1500,                     # Max jitter for fetch requests in milliseconds

  # ===== Server Configuration =====
  url: 'https://sse.togglecraft.io',      # SSE server URL
  api_domain: nil,                        # Custom API domain (for staging/dev)
  heartbeat_domain: nil,                  # Custom heartbeat domain (for staging/dev)

  # ===== Debugging =====
  debug: false,                           # Enable debug logging
  logger: Logger.new(STDOUT)              # Custom logger instance
)
```

---

## Connection Pooling

By default, the SDK automatically shares SSE connections between multiple client instances with the same `sdk_key`. This reduces resource usage and improves performance, especially in multi-process environments like Puma.

### How It Works

```ruby
# These two instances will share the same SSE connection
client1 = ToggleCraft::Client.new(
  sdk_key: 'my-sdk-key',
  share_connection: true  # default
)

client2 = ToggleCraft::Client.new(
  sdk_key: 'my-sdk-key',
  share_connection: true  # default
)

# Only one SSE connection is established
# Both clients receive the same flag updates
```

### Benefits

- ✅ Reduced network connections
- ✅ Lower memory usage
- ✅ Better handling of system limits
- ✅ Improved performance in multi-threaded/multi-process scenarios

### Multi-Process Environments (Puma)

Connection pooling is especially valuable with Puma workers:

```ruby
# config/puma.rb
workers 4        # 4 processes
threads 5, 5     # 5 threads per process

# config/initializers/togglecraft.rb
Rails.application.config.togglecraft = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  share_connection: true  # Each process gets its own connection
)
```

**Important:** Connection pooling is per-process, not per-thread. Each Puma worker process will have one shared connection across all its threads.

### Connection Pool Statistics

Monitor connection pool usage:

```ruby
stats = ToggleCraft::ConnectionPool.stats
# => {
#   connection_count: 2,
#   client_count: 5,
#   connections: {
#     "https://sse.togglecraft.io:sdk_abc123" => {
#       clients: 3,
#       connected: true
#     },
#     "https://sse.togglecraft.io:sdk_xyz789" => {
#       clients: 2,
#       connected: true
#     }
#   }
# }

puts "Total connections: #{stats[:connection_count]}"
puts "Total clients: #{stats[:client_count]}"
```

### When to Disable Connection Pooling

You might want dedicated connections when:

1. **Testing** - You need completely isolated connections
2. **Custom reconnection logic** - You're implementing your own reconnection strategy
3. **Different connection parameters** - Each instance needs different configuration

```ruby
client = ToggleCraft::Client.new(
  sdk_key: 'my-sdk-key',
  share_connection: false  # Use dedicated connection
)
```

### Advanced: Custom Connection Pool Keys

For advanced scenarios, you can create separate connection pools using custom keys:

```ruby
# These clients share a connection (pool "team-a")
client1 = ToggleCraft::Client.new(
  sdk_key: 'key-1',
  share_connection: true,
  connection_pool_key: 'team-a'
)

client2 = ToggleCraft::Client.new(
  sdk_key: 'key-2',
  share_connection: true,
  connection_pool_key: 'team-a'
)

# This client uses a separate connection (pool "team-b")
client3 = ToggleCraft::Client.new(
  sdk_key: 'key-3',
  share_connection: true,
  connection_pool_key: 'team-b'
)
```

**Use cases:**
- Multi-tenant applications with different SDK keys
- Isolating different parts of your application
- Custom connection management strategies

---

## Hybrid Reconnection Strategy

The SDK uses a **hybrid reconnection approach** that never gives up trying to reconnect, making it resilient to extended backend outages.

### How It Works

#### Phase 1: Fast Reconnection (first 10 attempts by default)

Uses exponential backoff with configurable parameters:

```
Attempt 1: 1 second
Attempt 2: 2 seconds
Attempt 3: 4 seconds
Attempt 4: 8 seconds
Attempt 5: 16 seconds
Attempt 6-10: 30 seconds (capped at max_reconnect_interval)
```

Total time in fast mode: **~3 minutes**

#### Phase 2: Slow Reconnection (after max fast attempts)

Switches to slower, indefinite reconnection:

```
Every 60 seconds forever
```

### Timeline Example

```
00:00 - Backend goes down
00:01 - Fast reconnection attempts (1s, 2s, 4s, ...)
03:00 - Switch to slow reconnection mode (every 60s)
10:00 - Backend comes back up
10:01 - Client reconnects successfully ✓
```

### Configuration

```ruby
client = ToggleCraft::Client.new(
  sdk_key: 'my-sdk-key',

  # Fast reconnection phase
  reconnect_interval: 1,            # Initial interval (1 second)
  max_reconnect_interval: 30,       # Max interval during fast phase (30 seconds)
  max_reconnect_attempts: 10,       # Attempts before switching to slow mode

  # Slow reconnection phase
  slow_reconnect_interval: 60       # Slow mode interval (60 seconds)
)
```

### Monitoring Reconnection

```ruby
reconnect_count = 0

client.on(:reconnecting) do
  reconnect_count += 1
  puts "Reconnection attempt ##{reconnect_count}"

  # Alert after many failed attempts
  if reconnect_count > 20
    alert_ops('ToggleCraft connection issues')
  end
end

client.on(:ready) do
  # Reset counter on successful connection
  reconnect_count = 0
  puts 'Successfully reconnected!'
end
```

### Best Practices

1. **Don't disable reconnection** - The hybrid strategy is designed to be resilient
2. **Monitor the `:reconnecting` event** - Track connection health
3. **Use cached flags** - App continues working during reconnection
4. **Alert on extended outages** - Set up monitoring after N failed attempts

---

## Rollout Stage Polling

Percentage flags can have scheduled stages that automatically transition over time. The SDK polls for these changes and updates flags accordingly.

### How It Works

```ruby
# Create a percentage flag with scheduled stages
flag = {
  type: 'percentage',
  percentage: 10,  # Base percentage
  rollout_stages: [
    { percentage: 10, start_at: Time.now.iso8601 },
    { percentage: 25, start_at: (Time.now + 3600).iso8601 },     # In 1 hour
    { percentage: 50, start_at: (Time.now + 7200).iso8601 },     # In 2 hours
    { percentage: 100, start_at: (Time.now + 86400).iso8601 }    # In 24 hours
  ]
}
```

**Polling Logic:**
1. Every 60 seconds (configurable), SDK checks all percentage flags
2. Compares current time against `start_at` and `end_at` timestamps
3. Finds most recent active stage
4. If percentage changed, updates flag and emits event

### Configuration

```ruby
client = ToggleCraft::Client.new(
  sdk_key: 'my-sdk-key',
  enable_rollout_stage_polling: true,  # Enable polling (default)
  rollout_stage_check_interval: 60     # Check every 60 seconds (default)
)
```

### Listening for Stage Changes

```ruby
client.on(:rollout_stage_changed) do |data|
  puts "Rollout stage changed at #{data[:timestamp]}"

  data[:flags].each do |flag_data|
    puts "#{flag_data[:key]}: #{flag_data[:old_percentage]}% → #{flag_data[:new_percentage]}%"

    # Optionally invalidate caches, refresh UI, etc.
    Rails.cache.delete("feature_#{flag_data[:key]}")
  end
end
```

### Manual Stage Check

```ruby
# Manually trigger a rollout stage check
client.check_rollout_stages
```

### Performance Impact

- **Minimal CPU** - Simple time comparison for each percentage flag
- **No network calls** - Uses local flag data
- **Cache invalidation** - Only clears cache for changed flags
- **Configurable interval** - Adjust `rollout_stage_check_interval` as needed

---

## Custom Cache Adapters

The SDK supports multiple cache adapters for different deployment scenarios.

### Memory Adapter (Default)

Fast, thread-safe in-memory caching:

```ruby
client = ToggleCraft::Client.new(
  sdk_key: 'my-sdk-key',
  cache_adapter: :memory,  # Default
  cache_ttl: 300           # 5 minutes
)
```

**Pros:**
- ✅ Fast (< 0.1ms cache hits)
- ✅ No external dependencies
- ✅ Thread-safe (`Concurrent::Map`)

**Cons:**
- ❌ Lost on process restart
- ❌ Not shared between processes

**Best for:** Single-process apps, development, testing

---

### Redis Adapter

Distributed caching across processes/servers:

```ruby
require 'redis'

redis = Redis.new(
  url: ENV['REDIS_URL'],
  ssl_params: { verify_mode: OpenSSL::SSL::VERIFY_PEER }
)

client = ToggleCraft::Client.new(
  sdk_key: 'my-sdk-key',
  cache_adapter: :redis,
  redis: redis,
  cache_ttl: 300
)
```

**Pros:**
- ✅ Survives process restarts
- ✅ Shared across processes/servers
- ✅ Configurable TTL
- ✅ External cache monitoring

**Cons:**
- ❌ Slower than memory (~1-5ms)
- ❌ Requires Redis server
- ❌ Network dependency

**Best for:** Multi-process production deployments, Puma workers, distributed systems

---

### Rails Cache Adapter

Integrate with Rails.cache:

```ruby
client = ToggleCraft::Client.new(
  sdk_key: 'my-sdk-key',
  cache_adapter: :rails,
  cache_ttl: 300
)
```

**Pros:**
- ✅ Uses existing Rails cache config
- ✅ Consistent with app caching strategy
- ✅ Supports all Rails cache stores (Redis, Memcached, file, etc.)

**Cons:**
- ❌ Requires Rails
- ❌ Performance depends on Rails cache backend

**Best for:** Rails applications with existing cache infrastructure

---

### Custom Cache Adapter

Implement your own cache adapter:

```ruby
class MyCustomAdapter
  def get(key)
    # Return cached value or nil
  end

  def set(key, value)
    # Store value
  end

  def delete(key)
    # Delete cached value
  end

  def clear
    # Clear all cached values
  end

  def has?(key)
    # Check if key exists
  end

  def keys
    # Return all keys
  end
end

client = ToggleCraft::Client.new(
  sdk_key: 'my-sdk-key',
  cache_adapter: MyCustomAdapter.new
)
```

---

## Thread Safety Deep Dive

The SDK is fully thread-safe and designed for multi-threaded Ruby environments.

### Thread-Safe Data Structures

```ruby
# Internal implementation uses concurrent-ruby

# Flag storage
@flags = Concurrent::Map.new            # Thread-safe hash

# State management
@ready = Concurrent::AtomicBoolean.new(false)
@connected = Concurrent::AtomicBoolean.new(false)

# Version tracking
@current_version = Concurrent::AtomicReference.new(nil)

# Listener protection
@listeners_lock = Mutex.new
@listeners = {}

# Event emission
@listeners_lock.synchronize do
  @listeners[event].each { |listener| listener.call(*args) }
end
```

### Safe for Multi-Threaded Environments

**Puma:**
```ruby
# config/puma.rb
workers 4
threads 5, 5

# Totally safe - each thread can call SDK concurrently
threads = 5.times.map do |i|
  Thread.new do
    client.enabled?("feature-#{i}", user: { id: Thread.current.object_id })
  end
end
```

**Sidekiq:**
```ruby
class MyWorker
  include Sidekiq::Worker
  sidekiq_options concurrency: 25  # 25 concurrent jobs

  def perform(user_id)
    # Safe to call from multiple workers
    if togglecraft.enabled?('feature', user: { id: user_id })
      # ...
    end
  end
end
```

### What's Protected

✅ **Thread-safe operations:**
- Flag evaluation (`enabled?`, `variant`, `in_percentage?`)
- Metadata queries (`all_flag_keys`, `has_flag?`, etc.)
- Event listener registration (`on`, `once`, `off`)
- Connection state (`connected?`, `ready?`)
- Flag updates from SSE

❌ **Not thread-safe (use external locking if needed):**
- Creating multiple clients concurrently during initialization
- Custom cache adapter implementations (you must ensure thread safety)

### Performance Under Concurrency

Benchmark with 100 threads, 10,000 evaluations each:

```ruby
require 'benchmark'

threads = 100.times.map do |i|
  Thread.new do
    10_000.times do
      client.enabled?('test-flag', user: { id: i })
    end
  end
end

time = Benchmark.realtime { threads.each(&:join) }
puts "#{1_000_000 / time} evaluations/second"
# => ~5,000,000 evaluations/second
```

---

## Server Configuration

### Custom SSE Server (Staging/Development)

```ruby
client = ToggleCraft::Client.new(
  sdk_key: 'dev-key',
  url: 'http://localhost:3000',          # Local development server
  api_domain: 'http://localhost:3000',   # HTTP API domain
  heartbeat_domain: 'http://localhost:3000'  # Heartbeat domain
)
```

### Self-Hosted Deployment

```ruby
client = ToggleCraft::Client.new(
  sdk_key: 'your-key',
  url: 'https://sse.yourdomain.com',
  api_domain: 'https://api.yourdomain.com',
  heartbeat_domain: 'https://api.yourdomain.com'
)
```

---

## Performance Optimization

### Evaluation Caching

The SDK automatically caches flag evaluations to avoid repeated rule evaluation:

```ruby
# First evaluation - computes rules
client.enabled?('feature', user: { id: '123' })  # ~0.5ms

# Subsequent evaluations within cache TTL - cached
client.enabled?('feature', user: { id: '123' })  # ~0.01ms
```

**Evaluation cache TTL:** 60 seconds (not configurable)

### Minimize Context Size

Only include necessary attributes in context:

```ruby
# ❌ BAD - Includes unnecessary data
context = {
  user: current_user.as_json  # Includes all user attributes
}

# ✅ GOOD - Only includes needed attributes
context = {
  user: {
    id: current_user.id,
    plan: current_user.plan
  }
}
```

### Connection Pooling Benefits

With connection pooling enabled:
- **Memory:** ~5MB per connection (vs ~5MB × N clients)
- **Network:** 1 SSE connection (vs N connections)
- **CPU:** Single heartbeat thread (vs N threads)

### Lazy Initialization

Don't connect until needed:

```ruby
# Create client but don't connect yet
client = ToggleCraft::Client.new(sdk_key: 'key')

# Connect only when needed
client.connect if user_needs_feature_flags?
```

### Batch Flag Checks

Check multiple flags efficiently:

```ruby
# ❌ Less efficient - Multiple context creations
enabled_a = client.enabled?('feature-a', user: { id: user.id })
enabled_b = client.enabled?('feature-b', user: { id: user.id })
enabled_c = client.enabled?('feature-c', user: { id: user.id })

# ✅ Better - Reuse context
context = { user: { id: user.id } }
enabled_a = client.enabled?('feature-a', context)
enabled_b = client.enabled?('feature-b', context)
enabled_c = client.enabled?('feature-c', context)
```

### Memory Management

Clean up resources when done:

```ruby
# In long-running processes
at_exit do
  client.destroy  # Stops threads, closes connections
end

# In tests
RSpec.configure do |config|
  config.after(:suite) do
    ToggleCraft::ConnectionPool.clear(force: true)
  end
end
```

---

## Production Deployment Checklist

Before deploying to production:

- [ ] SDK key stored in environment variables or encrypted credentials
- [ ] Connection pooling enabled (`share_connection: true`)
- [ ] Appropriate cache adapter selected (Redis for multi-process)
- [ ] Logger configured to use Rails.logger or production logger
- [ ] Debug mode disabled (`debug: false`)
- [ ] `at_exit` hook configured for cleanup
- [ ] Event handlers set up for monitoring (`:error`, `:disconnected`)
- [ ] HTTPS enforced (default)
- [ ] Connection limits considered for your infrastructure

---

## Monitoring and Observability

### Key Metrics to Track

```ruby
# Connection health
client.on(:disconnected) do
  StatsD.increment('togglecraft.disconnected')
end

client.on(:reconnecting) do
  StatsD.increment('togglecraft.reconnecting')
end

client.on(:ready) do
  StatsD.increment('togglecraft.connected')
end

# Flag evaluations (in your code)
def feature_enabled?(flag, context)
  start_time = Time.now
  result = togglecraft.enabled?(flag, context)
  duration = (Time.now - start_time) * 1000

  StatsD.histogram('togglecraft.evaluation_time', duration)
  StatsD.increment("togglecraft.flags.#{flag}.#{result ? 'enabled' : 'disabled'}")

  result
end

# Connection pool stats (periodic job)
# Run every 60 seconds
stats = ToggleCraft::ConnectionPool.stats
StatsD.gauge('togglecraft.connections', stats[:connection_count])
StatsD.gauge('togglecraft.clients', stats[:client_count])
```

### Logging Configuration

```ruby
# Production - Rails logger
client = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  logger: Rails.logger,
  debug: false  # Only log warnings and errors
)

# Development - Verbose logging
client = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  logger: Logger.new(STDOUT),
  debug: true  # Log all activity
)

# Custom logger
logger = Logger.new('log/togglecraft.log')
logger.level = Logger::INFO

client = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  logger: logger
)
```
