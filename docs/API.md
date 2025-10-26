# API Reference

Complete API documentation for the ToggleCraft Ruby SDK.

## Table of Contents

- [Client Configuration](#client-configuration)
- [Client Methods](#client-methods)
- [Event Handling](#event-handling)
- [Evaluation Context](#evaluation-context)
- [Flag Types](#flag-types)

## Client Configuration

### ToggleCraft::Client.new(config)

Create a new ToggleCraft client instance.

```ruby
client = ToggleCraft::Client.new(config)
```

#### Configuration Options

| Option | Type | Default | Description |
|--------|------|---------|-------------|
| `sdk_key` | String | **required** | Your SDK key from ToggleCraft dashboard |
| `enable_cache` | Boolean | `true` | Enable flag caching |
| `cache_adapter` | Symbol | `:memory` | Cache adapter: `:memory` or `:redis` |
| `cache_ttl` | Integer | `300` | Cache TTL in seconds (5 minutes) |
| `reconnect_interval` | Integer | `1` | Initial reconnect interval in seconds |
| `max_reconnect_interval` | Integer | `30` | Maximum reconnect interval for exponential backoff |
| `max_reconnect_attempts` | Integer | `10` | Max fast reconnection attempts before slow mode |
| `slow_reconnect_interval` | Integer | `60` | Slow reconnection interval after max attempts |
| `share_connection` | Boolean | `true` | Share SSE connections between instances |
| `connection_pool_key` | String | `nil` | Custom connection pool key (advanced use only) |
| `enable_rollout_stage_polling` | Boolean | `true` | Enable automatic rollout stage checking |
| `rollout_stage_check_interval` | Integer | `60` | Interval for checking rollout stages in seconds |
| `fetch_jitter` | Integer | `1500` | Maximum jitter in milliseconds for fetch requests |
| `debug` | Boolean | `false` | Enable debug logging |
| `logger` | Logger | `Logger.new(STDOUT)` | Logger instance |

#### Example

```ruby
client = ToggleCraft::Client.new(
  # Required
  sdk_key: 'your-sdk-key',

  # Optional - Caching
  enable_cache: true,
  cache_adapter: :memory,
  cache_ttl: 300,

  # Optional - Connection
  reconnect_interval: 1,
  max_reconnect_interval: 30,
  share_connection: true,

  # Optional - Debugging
  debug: true,
  logger: Rails.logger
)
```

## Client Methods

### Connection Methods

#### `#connect → void`

Connect to the SSE server and retrieve initial flags.

```ruby
client.connect
```

**Returns:** nil

**Raises:** StandardError if connection fails

---

#### `#disconnect → void`

Disconnect from the SSE server.

```ruby
client.disconnect
```

---

#### `#reconnect → void`

Manually reconnect to the SSE server.

```ruby
client.reconnect
```

**Returns:** nil

---

#### `#connected? → Boolean`

Check if connected to SSE server.

```ruby
if client.connected?
  puts 'Connected to SSE'
end
```

**Returns:** `true` if connected, `false` otherwise

---

#### `#ready? → Boolean`

Check if the client is ready with flags loaded.

```ruby
if client.ready?
  puts 'Flags are loaded'
end
```

**Returns:** `true` if ready, `false` otherwise

---

#### `#wait_for_ready(timeout: 5) → void`

Wait for the client to be ready with flags loaded.

```ruby
# Wait up to 5 seconds (default)
client.wait_for_ready

# Wait up to 10 seconds
client.wait_for_ready(timeout: 10)

# Wait indefinitely (not recommended)
client.wait_for_ready(timeout: nil)
```

**Parameters:**
- `timeout` (Integer, optional) - Timeout in seconds (default: 5)

**Returns:** nil

**Raises:** RuntimeError if timeout is reached

---

### Flag Evaluation Methods

#### `#enabled?(flag_key, context = {}, default: false) → Boolean`

Evaluate a boolean feature flag.

```ruby
is_enabled = client.enabled?('dark-mode', {
  user: { id: '123', email: 'user@example.com' }
}, default: false)
```

**Parameters:**
- `flag_key` (String, required) - The flag identifier
- `context` (Hash, optional) - Evaluation context with user/request/device data
- `default` (Boolean, optional) - Default value if flag doesn't exist (default: `false`)

**Returns:** Boolean indicating if flag is enabled

---

#### `#variant(flag_key, context = {}, default: nil) → String | nil`

Get the variant for a multivariate flag.

```ruby
variant = client.variant('button-color', context, default: 'blue')
# Returns: 'red', 'green', 'blue', etc.
```

**Parameters:**
- `flag_key` (String, required) - The flag identifier
- `context` (Hash, optional) - Evaluation context
- `default` (String|nil, optional) - Default variant if flag doesn't exist (default: `nil`)

**Returns:** Variant key as string, or `nil` if not found

---

#### `#in_percentage?(flag_key, context = {}, default: false) → Boolean`

Check if user is included in percentage rollout.

```ruby
is_included = client.in_percentage?('new-algorithm', {
  user: { id: '123' }  # user.id required for consistent hashing
}, default: false)
```

**Parameters:**
- `flag_key` (String, required) - The flag identifier
- `context` (Hash, optional) - Evaluation context (**must include user.id for consistent hashing**)
- `default` (Boolean, optional) - Default value if flag doesn't exist (default: `false`)

**Returns:** Boolean indicating if user is in rollout percentage

---

### Metadata Methods

#### `#all_flag_keys → Array<String>`

Get all available flag keys.

```ruby
flag_keys = client.all_flag_keys
# => ['feature-1', 'feature-2', 'ab-test']
```

**Returns:** Array of flag key strings

---

#### `#flag_metadata(flag_key) → Hash | nil`

Get metadata for a specific flag.

```ruby
metadata = client.flag_metadata('my-flag')
# => { type: 'boolean', enabled: true, value: true }
```

**Returns:** Hash with flag metadata, or `nil` if flag doesn't exist

---

#### `#percentage(flag_key) → Integer | nil`

Get current percentage for a percentage rollout flag (including active rollout stages).

```ruby
pct = client.percentage('gradual-rollout')
# => 50
```

**Returns:** Current percentage (0-100), or `nil` if not a percentage flag

---

#### `#has_flag?(flag_key) → Boolean`

Check if a flag exists.

```ruby
if client.has_flag?('new-feature')
  puts 'Flag exists'
end
```

**Returns:** `true` if flag exists, `false` otherwise

---

### Event Methods

#### `#on(event, &block) → void`

Register an event listener.

```ruby
client.on(:ready) do
  puts 'Client is ready'
end

client.on(:flags_updated) do |flags|
  puts "Flags updated: #{flags.keys.join(', ')}"
end

client.on(:error) do |error|
  logger.error "ToggleCraft error: #{error}"
end
```

**Parameters:**
- `event` (Symbol, required) - Event name (`:ready`, `:flags_updated`, `:error`, `:disconnected`, `:reconnecting`, `:rollout_stage_changed`)
- `block` (Proc, required) - Event handler block

**Returns:** nil

---

#### `#once(event, &block) → void`

Register a one-time event listener (automatically removed after first trigger).

```ruby
client.once(:ready) do
  puts 'This will only run once'
end
```

**Parameters:**
- `event` (Symbol, required) - Event name
- `block` (Proc, required) - Event handler block

**Returns:** nil

---

#### `#off(event, callable = nil) → void`

Remove event listener(s).

```ruby
# Remove all listeners for an event
client.off(:ready)

# Remove specific listener
handler = proc { puts 'Ready!' }
client.on(:ready, &handler)
client.off(:ready, handler)
```

**Parameters:**
- `event` (Symbol, required) - Event name
- `callable` (Proc, optional) - Specific listener to remove (if nil, removes all)

**Returns:** nil

---

### Lifecycle Methods

#### `#destroy → void`

Clean up resources and disconnect.

```ruby
# On application shutdown
at_exit do
  client.destroy
end
```

**Returns:** nil

---

## Event Handling

### Available Events

| Event | Payload | Description |
|-------|---------|-------------|
| `:ready` | none | Fired once when initial flags are loaded |
| `:flags_updated` | `flags` (Hash) | Fired when any flags change |
| `:rollout_stage_changed` | `data` (Hash) | Fired when scheduled rollout stage becomes active |
| `:disconnected` | none | Fired when connection is lost |
| `:reconnecting` | none | Fired when attempting to reconnect |
| `:error` | `error` (Exception) | Fired on various errors |

### Event Examples

```ruby
# Ready event
client.on(:ready) do
  puts 'Client ready, flags loaded'
end

# Flags updated event
client.on(:flags_updated) do |flags|
  puts "Updated flags: #{flags.keys.join(', ')}"
  # Refresh UI or re-evaluate flags
end

# Rollout stage changed event
client.on(:rollout_stage_changed) do |data|
  puts "Rollout stage changed at #{data[:timestamp]}"
  data[:flags].each do |flag_data|
    puts "#{flag_data[:key]}: #{flag_data[:old_percentage]}% → #{flag_data[:new_percentage]}%"
  end
end

# Disconnected event
client.on(:disconnected) do
  puts 'Connection lost, using cached flags'
end

# Reconnecting event
client.on(:reconnecting) do
  puts 'Attempting to reconnect...'
end

# Error event
client.on(:error) do |error|
  logger.error "ToggleCraft error: #{error.message}"
  logger.error error.backtrace.join("\n")
end
```

## Evaluation Context

The evaluation context is a hash that provides data for targeting rules. All keys should be symbols.

### Structure

```ruby
context = {
  user: {
    id: 'user-123',          # Required for consistent evaluation
    email: 'user@example.com',
    name: 'John Doe',
    plan: 'premium',
    role: 'admin',
    created_at: '2024-01-01',
    # Any custom attributes
  },
  request: {
    ip: '192.168.1.1',
    country: 'US',
    user_agent: 'Mozilla/5.0...',
    # Any custom attributes
  },
  device: {
    type: 'mobile',
    os: 'iOS',
    version: '17.0',
    # Any custom attributes
  },
  # Any custom top-level attributes
  company_id: 'acme-corp',
  subscription_tier: 'enterprise'
}
```

### Nested Property Access

The SDK supports dot notation for nested properties in targeting rules:

```ruby
# Rule can target: user.plan
context = {
  user: {
    plan: 'premium'
  }
}

# Rule can target: device.os
context = {
  device: {
    os: 'iOS'
  }
}
```

### Best Practices

1. **Always include `user.id`** for consistent percentage rollouts and multivariate distribution
2. **Use symbols for keys** (`:user`, not `'user'`)
3. **Keep context minimal** - only include attributes needed for targeting
4. **Don't include sensitive data** - context may be logged for debugging

## Flag Types

### Boolean Flags

Enable/disable features with optional targeting rules.

```ruby
# Simple check
enabled = client.enabled?('feature-name')

# With context
enabled = client.enabled?('feature-name', {
  user: { id: '123', plan: 'premium' }
})

# With default value
enabled = client.enabled?('feature-name', {}, default: true)
```

**Return value:** `true` or `false`

---

### Multivariate Flags

A/B/n testing with weighted distribution or targeting rules.

```ruby
# Get variant
variant = client.variant('ab-test')

# With context (for consistent bucketing)
variant = client.variant('ab-test', {
  user: { id: '123' }  # Same user always gets same variant
})

# With default
variant = client.variant('ab-test', {}, default: 'control')

# Use variant
case variant
when 'variant-a'
  show_option_a
when 'variant-b'
  show_option_b
else
  show_control
end
```

**Return value:** String variant key or `nil`

---

### Percentage Rollouts

Gradual rollouts with consistent user bucketing.

```ruby
# Check if user is in rollout
in_rollout = client.in_percentage?('gradual-rollout', {
  user: { id: '123' }  # REQUIRED for consistent bucketing
})

# With default
in_rollout = client.in_percentage?('gradual-rollout', {
  user: { id: '123' }
}, default: false)
```

**Return value:** `true` or `false`

**Important:** Always provide `user.id` in context for consistent bucketing. Without it, evaluation uses a random value and results will be inconsistent.

---

## Error Handling

The SDK is designed to fail gracefully and never raise exceptions during flag evaluation.

### Safe Evaluation

```ruby
# Always returns a boolean, never raises
enabled = client.enabled?('unknown-flag')  # => false

# Returns default if flag doesn't exist
enabled = client.enabled?('unknown-flag', {}, default: true)  # => true

# Returns nil if variant not found
variant = client.variant('unknown-flag')  # => nil

# Returns default variant
variant = client.variant('unknown-flag', {}, default: 'control')  # => 'control'
```

### Connection Errors

```ruby
# Connection errors emit :error event but don't raise
begin
  client.connect
rescue StandardError => e
  # Handle error if needed
  logger.error "Failed to connect: #{e}"
end

# Listen for errors
client.on(:error) do |error|
  logger.error "ToggleCraft error: #{error}"
end
```

### Graceful Degradation

When connection is lost:
1. Client emits `:disconnected` event
2. Cached flags continue to work
3. New evaluations use cached flags or defaults
4. Client automatically attempts to reconnect

```ruby
client.on(:disconnected) do
  # Client will use cached flags
  # No action needed, automatic reconnection enabled
end

client.on(:reconnecting) do
  # Client is attempting to reconnect
end
```

## Thread Safety

All public methods are thread-safe and can be called from multiple threads concurrently:

```ruby
# Safe to call from multiple threads
threads = 10.times.map do |i|
  Thread.new do
    client.enabled?("feature-#{i}", user: { id: Thread.current.object_id })
  end
end

threads.each(&:join)
```

The SDK uses:
- `Concurrent::Map` for thread-safe flag storage
- `Concurrent::AtomicBoolean` for state management
- `Mutex` for listener operations

## Performance

- **Flag evaluation:** < 1ms (local evaluation, no network calls)
- **Initial connection:** < 100ms
- **Cache hit:** < 0.1ms
- **Memory footprint:** < 10MB for 1000 flags

## Rails Integration

### Helper Method Pattern

```ruby
# app/controllers/application_controller.rb
class ApplicationController < ActionController::Base
  helper_method :togglecraft, :feature_enabled?

  private

  def togglecraft
    Rails.application.config.togglecraft
  end

  def feature_enabled?(flag_key, additional_context = {})
    context = additional_context.merge(user: current_user_context)
    togglecraft.enabled?(flag_key, context)
  end

  def current_user_context
    return {} unless current_user
    {
      id: current_user.id,
      email: current_user.email,
      plan: current_user.plan
    }
  end
end
```

### View Helpers

```erb
<% if feature_enabled?('premium-dashboard') %>
  <%= render 'premium_dashboard' %>
<% else %>
  <%= render 'standard_dashboard' %>
<% end %>
```

## Complete Example

```ruby
require 'togglecraft'

# Initialize
client = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  enable_cache: true,
  cache_adapter: :memory,
  debug: false,
  logger: Logger.new(STDOUT)
)

# Set up event handlers
client.on(:ready) { puts 'Client ready!' }
client.on(:error) { |e| puts "Error: #{e}" }
client.on(:flags_updated) { |flags| puts "Updated: #{flags.keys}" }

# Connect
client.connect
client.wait_for_ready

# Define context
context = {
  user: {
    id: '123',
    email: 'user@example.com',
    plan: 'premium'
  }
}

# Evaluate flags
if client.enabled?('new-feature', context)
  puts 'Feature enabled!'
end

variant = client.variant('ab-test', context)
puts "Variant: #{variant}"

if client.in_percentage?('rollout', context)
  puts 'User is in rollout!'
end

# Clean up
at_exit { client.destroy }
```
