# ToggleCraft Ruby SDK - Comprehensive Implementation Plan

Based on thorough analysis of the JavaScript SDK, this document provides a complete plan to create a Ruby client SDK that mirrors its functionality while following Ruby best practices.

---

## 📋 Executive Summary

The ToggleCraft Ruby SDK will be a feature-complete Ruby gem providing real-time feature flag management with Server-Sent Events (SSE) streaming, local evaluation, smart caching, and automatic reconnection. It will mirror the JavaScript SDK's architecture while following Ruby best practices and conventions.

---

## 🏗️ Architecture Overview

### Core Components (Mirroring JS SDK)

```
togglecraft-ruby-sdk/
├── lib/
│   ├── togglecraft.rb                    # Main entry point (index.js)
│   └── togglecraft/
│       ├── client.rb                     # Main client class (client.js)
│       ├── sse_connection.rb             # SSE connection manager (sse-connection.js)
│       ├── connection_pool.rb            # Connection pooling (connection-pool.js)
│       ├── shared_sse_connection.rb      # Shared connections (shared-sse-connection.js)
│       ├── evaluator.rb                  # Flag evaluation engine (evaluator.js)
│       ├── cache.rb                      # Caching layer (cache.js)
│       ├── cache/                        # Cache adapters
│       │   ├── memory_adapter.rb
│       │   └── redis_adapter.rb
│       ├── utils.rb                      # Utility functions (utils.js)
│       ├── types.rb                      # Type definitions / constants
│       └── version.rb                    # Version constant
├── spec/                                  # RSpec tests (mirrors tests/)
│   ├── spec_helper.rb
│   ├── client_spec.rb
│   ├── sse_connection_spec.rb
│   ├── connection_pool_spec.rb
│   ├── evaluator_spec.rb
│   ├── cache_spec.rb
│   └── utils_spec.rb
├── examples/                              # Usage examples
│   ├── basic_usage.rb
│   ├── rails_integration.rb
│   └── sidekiq_worker.rb
├── docs/                                  # Documentation
│   ├── API.md
│   ├── ADVANCED.md
│   └── TROUBLESHOOTING.md
├── togglecraft.gemspec                    # Gem specification
├── Gemfile
├── Rakefile
├── README.md
├── CHANGELOG.md
├── LICENSE
└── .github/
    └── workflows/
        └── ci.yml                         # GitHub Actions CI
```

---

## 📦 Gem Dependencies

### Runtime Dependencies
- **ld-eventsource** (~> 2.2): Mature SSE client library from LaunchDarkly
- **concurrent-ruby** (~> 1.2): Thread-safe data structures and utilities
- **connection_pool** (~> 2.4): Connection pooling support
- **http** (~> 5.0): HTTP client for heartbeat requests

### Development Dependencies
- **rspec** (~> 3.12): Testing framework
- **webmock** (~> 3.19): HTTP request stubbing
- **simplecov** (~> 0.22): Code coverage
- **rubocop** (~> 1.59): Ruby linter
- **yard** (~> 0.9): Documentation generator
- **redis** (~> 5.0): For testing Redis adapter

---

## 🔑 Key Design Decisions

### 1. **SSE Client Library: ld-eventsource**
- **Why**: Mature, actively maintained, used by LaunchDarkly (enterprise-grade)
- **Features**: Worker thread, persistent connections, automatic reconnection
- **API Pattern**: Event-driven with callbacks (similar to JS EventSource)

### 2. **Thread Safety**
- Use `Concurrent::Map` for thread-safe flag storage
- Use `Mutex` for connection state management
- Connection pool uses thread-safe structures
- Critical for Rails multi-threaded environments (Puma, Sidekiq)

### 3. **Caching Strategy**
- **Memory Adapter**: Default, uses `Concurrent::Map`
- **Redis Adapter**: Optional for distributed systems
- **Rails Cache Adapter**: Integrates with Rails.cache
- TTL support with automatic cleanup

### 4. **Connection Management**
- **Singleton Pattern**: One connection per SDK key (like JS)
- **Connection Pooling**: Share connections across client instances
- **Heartbeat Mechanism**: HTTP POST every 5 minutes (0-30s jitter)
- **Zombie Prevention**: Only send heartbeat when SSE state == OPEN

### 5. **Error Handling**
- **Graceful Degradation**: Return defaults on errors, never raise
- **Logging**: Use Ruby's Logger, configurable levels
- **Reconnection**: Exponential backoff → slow mode after max attempts

### 6. **Event System**
- Similar to JS: `:ready`, `:flags_updated`, `:error`, `:disconnected`, `:reconnecting`, `:rollout_stage_changed`
- Implement using observer pattern or event emitter gem

---

## 📝 Detailed Component Specifications

### 1. **ToggleCraft::Client** (lib/togglecraft/client.rb)

**Purpose**: Main SDK interface (mirrors client.js)

**Key Methods**:
```ruby
class ToggleCraft::Client
  # Initialization
  def initialize(sdk_key:, **options)

  # Connection management
  def connect
  def disconnect
  def reconnect
  def ready?
  def connected?
  def wait_for_ready(timeout: 5)

  # Flag evaluation (three flag types)
  def enabled?(flag_key, context = {}, default: false)
  def variant(flag_key, context = {}, default: nil)
  def in_percentage?(flag_key, context = {}, default: false)
  def evaluate(flag_key, context = {}, default: false)

  # Metadata
  def all_flag_keys
  def flag_metadata(flag_key)
  def percentage(flag_key)
  def has_flag?(flag_key)

  # Events
  def on(event, &block)
  def once(event, &block)
  def off(event, callable = nil)

  # Lifecycle
  def destroy
end
```

**Configuration Options** (mirrors JS config):
```ruby
{
  url: 'https://sse.togglecraft.io',
  enable_cache: true,
  cache_adapter: :memory,  # :memory, :redis, :rails
  cache_ttl: 300,          # seconds (5 minutes)
  reconnect_interval: 1,
  max_reconnect_interval: 30,
  max_reconnect_attempts: 10,
  slow_reconnect_interval: 60,
  share_connection: true,
  debug: false,
  enable_rollout_stage_polling: true,
  rollout_stage_check_interval: 60,
  fetch_jitter: 1500,      # milliseconds
  api_domain: 'https://togglecraft.io',
  logger: Logger.new(STDOUT)
}
```

**State Management**:
- `@flags`: `Concurrent::Map` (thread-safe)
- `@ready`: `Concurrent::AtomicBoolean`
- `@current_version`: `Concurrent::AtomicReference`
- `@listeners`: Hash of event arrays
- `@connection`: SSEConnection or SharedSSEConnection
- `@cache`: Cache instance
- `@evaluator`: Evaluator instance

**Key Behaviors**:
1. **Version-based architecture**: SSE sends version updates → HTTP fetch for full payload
2. **Jitter on updates**: 0-1500ms delay to prevent thundering herd (0ms on first connection)
3. **Rollout stage polling**: Check every 60s for time-based percentage changes
4. **Cache integration**: Load from cache on init, update cache on flag changes

---

### 2. **ToggleCraft::SSEConnection** (lib/togglecraft/sse_connection.rb)

**Purpose**: Manage SSE connection with heartbeat (mirrors sse-connection.js)

**Key Features**:
```ruby
class ToggleCraft::SSEConnection
  def initialize(url:, sdk_key:, **options)
  def connect
  def disconnect
  def reconnect
  def connected?

  private

  def start_heartbeat
  def stop_heartbeat
  def send_heartbeat
  def handle_disconnection
  def schedule_reconnection
end
```

**SSE Implementation**:
```ruby
# Using ld-eventsource gem
@sse_client = SSE::Client.new(sse_url, headers: headers) do |client|
  client.on_event do |event|
    handle_message(event.data)
  end

  client.on_error do |error|
    handle_error(error)
  end
end
```

**Heartbeat Logic** (CRITICAL - prevents zombie connections):
```ruby
def send_heartbeat
  # CRITICAL: Check actual SSE state, not just internal flag
  return unless @sse_client&.ready_state == :open
  return unless @connection_id

  # Add 0-30s jitter
  jitter = rand(0..30)
  sleep(jitter)

  # HTTP POST to heartbeat endpoint
  response = HTTP.post(
    "#{@heartbeat_domain}/api/v1/heartbeat",
    headers: {
      'X-SDK-Key' => @sdk_key,
      'X-Connection-ID' => @connection_id
    }
  )

  # Handle 404 (connection not found) - reconnect
  if response.status == 404
    disconnect
    schedule_reconnection
  end
end
```

**Reconnection Strategy**:
1. **Fast mode**: Exponential backoff (1s → 2s → 4s → ... → 30s max)
2. **After 10 attempts**: Switch to slow mode (60s interval)
3. **Hybrid approach**: Prevents infinite fast retries

---

### 3. **ToggleCraft::Evaluator** (lib/togglecraft/evaluator.rb)

**Purpose**: Local flag evaluation engine (mirrors evaluator.js)

**Evaluation Methods**:
```ruby
class ToggleCraft::Evaluator
  def initialize
    @flags = Concurrent::Map.new
  end

  def update_flags(flags)

  # Three flag types
  def evaluate_boolean(flag_key, context, default)
  def evaluate_multivariate(flag_key, context, default)
  def evaluate_percentage(flag_key, context, default)

  # Generic evaluator
  def evaluate(flag_key, context, default)

  # Rule evaluation
  def evaluate_rule(rule, context)
  def evaluate_condition(condition, context)

  # Utilities
  def percentage(flag_key)
  def current_percentage_for_flag(flag)
  def flag_metadata(flag_key)
  def flag_keys
  def has_flag?(flag_key)
end
```

**Key Algorithms**:

**1. Rule Evaluation** (with AND/OR combinators):
```ruby
def evaluate_rule(rule, context)
  return false if rule[:conditions].empty?

  result = nil
  previous_combinator = nil

  rule[:conditions].each do |condition|
    condition_result = evaluate_condition(condition, context)

    if result.nil?
      result = condition_result
    else
      result = case previous_combinator
      when 'OR'
        result || condition_result
      else
        result && condition_result
      end
    end

    previous_combinator = condition[:combinator] || 'AND'

    # Early exit optimizations
    return false if !result && previous_combinator == 'AND'
    return true if result && previous_combinator == 'OR'
  end

  result || false
end
```

**2. Percentage Rollout** (consistent hashing):
```ruby
def evaluate_percentage(flag_key, context, default)
  flag = @flags[flag_key]
  return default unless flag && flag[:type] == 'percentage'
  return false unless flag[:enabled]

  # Check rules first
  if flag[:rules]
    flag[:rules].each do |rule|
      return rule[:enabled] if evaluate_rule(rule, context)
    end
  end

  # Get current percentage (considering rollout stages)
  percentage = current_percentage_for_flag(flag)
  return false if percentage <= 0
  return true if percentage >= 100

  # Consistent hashing
  user_id = context.dig(:user, :id) || context.dig(:user, :email) || SecureRandom.uuid
  hash_value = Utils.hash_key("#{flag_key}:#{user_id}")

  hash_value < percentage
end
```

**3. Rollout Stages** (time-based percentage transitions):
```ruby
def current_percentage_for_flag(flag)
  return flag[:percentage] if flag[:rollout_stages].nil? || flag[:rollout_stages].empty?

  now = Time.now
  active_stage = nil
  latest_start_time = nil

  flag[:rollout_stages].each do |stage|
    start_at = Time.parse(stage[:start_at])
    end_at = stage[:end_at] ? Time.parse(stage[:end_at]) : nil

    is_active = start_at <= now && (end_at.nil? || end_at > now)

    if is_active && (latest_start_time.nil? || start_at > latest_start_time)
      active_stage = stage
      latest_start_time = start_at
    end
  end

  active_stage ? active_stage[:percentage] : flag[:percentage]
end
```

**4. Operators** (14 total, including semver):
```ruby
# In Utils module
OPERATORS = %w[
  equals not_equals contains not_contains starts_with ends_with
  in not_in gt gte lt lte between regex
  semver_eq semver_gt semver_gte semver_lt semver_lte
]

def self.evaluate_operator(attribute_value, operator, condition_values)
  return ['not_equals', 'not_in'].include?(operator) if attribute_value.nil?

  case operator
  when 'equals'
    attribute_value.to_s.downcase == condition_values[0].to_s.downcase
  when 'semver_gt'
    compare_semver(attribute_value, condition_values[0]) > 0
  # ... etc
  end
end
```

---

### 4. **ToggleCraft::Cache** (lib/togglecraft/cache.rb)

**Purpose**: Multi-adapter caching layer (mirrors cache.js)

**Adapters**:

**Memory Adapter** (default):
```ruby
class ToggleCraft::Cache::MemoryAdapter
  def initialize
    @store = Concurrent::Map.new
  end

  def get(key)
  def set(key, value)
  def delete(key)
  def clear
  def has?(key)
  def keys
end
```

**Redis Adapter** (distributed caching):
```ruby
class ToggleCraft::Cache::RedisAdapter
  def initialize(redis: nil, prefix: 'togglecraft:')
    @redis = redis || Redis.new
    @prefix = prefix
  end

  # Same interface as MemoryAdapter
end
```

**Cache Entry Format**:
```ruby
{
  value: <actual_value>,
  timestamp: <Time.now.to_i>,
  ttl: <ttl_in_seconds>
}
```

**Cache Operations**:
```ruby
class ToggleCraft::Cache
  def get(key)
    entry = @adapter.get(key)
    return nil unless entry
    return nil if expired?(entry)
    entry[:value]
  end

  def set(key, value, ttl: nil)
    entry = {
      value: value,
      timestamp: Time.now.to_i,
      ttl: ttl || @default_ttl
    }
    @adapter.set(key, entry)
  end

  def all_flags
    flags = {}
    @adapter.keys.each do |key|
      next unless key.start_with?('flag:')
      flag_key = key.sub('flag:', '')
      value = get(key)
      flags[flag_key] = value if value
    end
    flags
  end

  def set_all_flags(flags, ttl: nil)
    flags.each do |key, value|
      set("flag:#{key}", value, ttl: ttl)
    end
  end
end
```

---

### 5. **ToggleCraft::ConnectionPool** (lib/togglecraft/connection_pool.rb)

**Purpose**: Share SSE connections across clients (mirrors connection-pool.js)

```ruby
class ToggleCraft::ConnectionPool
  class << self
    def connections
      @connections ||= Concurrent::Map.new
    end

    def get_connection(config)
      return nil unless config[:share_connection]

      pool_key = generate_pool_key(config)

      connections[pool_key] ||= begin
        connection = SharedSSEConnection.new(config, pool_key)

        # Clean up when empty
        connection.on_empty do
          connections.delete(pool_key)
        end

        connection
      end
    end

    def generate_pool_key(config)
      config[:connection_pool_key] || "#{config[:url]}:#{config[:sdk_key]}"
    end

    def stats
      {
        total_connections: connections.size,
        connections: connections.map { |key, conn|
          {
            key: key,
            client_count: conn.client_count,
            connected: conn.connected?
          }
        }
      }
    end

    def clear(force: false)
      connections.each_value(&:force_disconnect) if force
      connections.clear
    end
  end
end
```

---

### 6. **ToggleCraft::Utils** (lib/togglecraft/utils.rb)

**Purpose**: Utility functions (mirrors utils.js)

```ruby
module ToggleCraft::Utils
  # Consistent hashing for percentage rollouts
  # Returns 0-100
  def self.hash_key(key)
    hash = 0
    key.each_char do |char|
      hash = ((hash << 5) - hash) + char.ord
      hash = hash & hash  # Convert to 32-bit integer
    end
    hash.abs % 100
  end

  # Nested property access (dot notation)
  def self.get_nested_property(obj, path)
    return nil unless obj && path

    keys = path.to_s.split('.')
    current = obj

    keys.each do |key|
      return nil if current.nil?
      current = current[key.to_sym] || current[key.to_s]
    end

    current
  end

  # Semantic version comparison
  def self.compare_semver(version1, version2)
    v1_parts = version1.split('.').map(&:to_i)
    v2_parts = version2.split('.').map(&:to_i)

    3.times do |i|
      part1 = v1_parts[i] || 0
      part2 = v2_parts[i] || 0

      return 1 if part1 > part2
      return -1 if part1 < part2
    end

    0
  end

  # Generate random jitter (0 to max_jitter milliseconds)
  def self.generate_jitter(max_jitter_ms = 1500)
    rand(0..max_jitter_ms)
  end

  # Cache key generation
  def self.create_cache_key(flag_key, context)
    user_id = context.dig(:user, :id) || context.dig(:user, :email) || 'anonymous'
    "#{flag_key}:#{user_id}"
  end

  # Operator evaluation (14 operators)
  def self.evaluate_operator(attribute_value, operator, condition_values)
    # ... implementation for all 14 operators
  end
end
```

---

## 🔒 Thread Safety Considerations

### Critical Sections:
1. **Flag Storage**: Use `Concurrent::Map` for @flags
2. **Connection State**: Use `Concurrent::AtomicBoolean` for @ready, @connected
3. **Version Tracking**: Use `Concurrent::AtomicReference` for @current_version
4. **Event Listeners**: Protect listener arrays with `Mutex`
5. **HTTP Fetching**: Use `Concurrent::AtomicBoolean` for @fetch_in_progress

### Example Pattern:
```ruby
class ToggleCraft::Client
  def initialize(**options)
    @flags = Concurrent::Map.new
    @ready = Concurrent::AtomicBoolean.new(false)
    @connected = Concurrent::AtomicBoolean.new(false)
    @current_version = Concurrent::AtomicReference.new(nil)
    @fetch_lock = Mutex.new
    @listeners_lock = Mutex.new
  end

  def emit(event, *args)
    listeners = @listeners_lock.synchronize { @listeners[event].dup }
    listeners.each { |listener| listener.call(*args) }
  end
end
```

---

## 📚 API Documentation (Mirroring JS SDK)

### Basic Usage

```ruby
require 'togglecraft'

# Initialize client
client = ToggleCraft::Client.new(
  sdk_key: 'your-sdk-key'
)

# Connect and wait for flags
client.connect
client.wait_for_ready

# Use flags
if client.enabled?('new-feature', user: { id: '123' })
  # Feature is enabled
end

# Multivariate flags
variant = client.variant('checkout-flow', user: { id: '123' })
case variant
when 'one-page'
  render_one_page_checkout
when 'multi-step'
  render_multi_step_checkout
end

# Percentage rollouts
if client.in_percentage?('new-algorithm', user: { id: '123' })
  use_new_algorithm
end

# Cleanup
client.destroy
```

### Rails Integration

```ruby
# config/initializers/togglecraft.rb
Rails.application.config.togglecraft = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  cache_adapter: :rails,  # Use Rails.cache
  logger: Rails.logger,
  debug: Rails.env.development?
)

Rails.application.config.togglecraft.connect

# Cleanup on shutdown
at_exit do
  Rails.application.config.togglecraft.destroy
end

# In controllers/models
def togglecraft
  Rails.application.config.togglecraft
end

# Usage
if togglecraft.enabled?('premium-feature', user: { id: current_user.id })
  # Show premium feature
end
```

### Sidekiq Worker

```ruby
class FeatureWorker
  include Sidekiq::Worker

  # Reuse connection across workers
  def togglecraft
    @togglecraft ||= ToggleCraft::Client.new(
      sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
      share_connection: true  # Share connection with other workers
    )
  end

  def perform(user_id)
    togglecraft.connect unless togglecraft.connected?

    if togglecraft.enabled?('batch-processing', user: { id: user_id })
      # Use new batch processing
    end
  end
end
```

---

## 🧪 Testing Strategy

### Unit Tests (RSpec)

**Client Spec**:
```ruby
RSpec.describe ToggleCraft::Client do
  let(:sdk_key) { 'test-key' }
  let(:client) { described_class.new(sdk_key: sdk_key, share_connection: false) }

  describe '#enabled?' do
    context 'when flag is enabled' do
      it 'returns true'
    end

    context 'when flag is disabled' do
      it 'returns false'
    end

    context 'when flag does not exist' do
      it 'returns default value'
    end

    context 'with targeting rules' do
      it 'evaluates rules correctly'
    end
  end

  describe '#variant' do
    # ... multivariate tests
  end

  describe '#in_percentage?' do
    context 'with consistent hashing' do
      it 'returns consistent results for same user'
    end

    context 'with rollout stages' do
      it 'uses stage percentage when active'
      it 'falls back to base percentage when stage inactive'
    end
  end

  describe 'connection management' do
    it 'connects to SSE server'
    it 'reconnects on disconnection'
    it 'loads flags from cache on init'
  end
end
```

**Evaluator Spec**:
```ruby
RSpec.describe ToggleCraft::Evaluator do
  describe 'operators' do
    it 'evaluates equals operator'
    it 'evaluates in operator'
    it 'evaluates regex operator'
    it 'evaluates semver operators'
  end

  describe 'rule combinators' do
    it 'evaluates AND combinator'
    it 'evaluates OR combinator'
    it 'handles mixed combinators'
  end
end
```

**Mock SSE Server**:
```ruby
# Use WebMock to stub SSE connections
WebMock.stub_request(:get, /sse.togglecraft.io\/events/)
  .to_return(
    status: 200,
    body: "event: message\ndata: #{flags_payload.to_json}\n\n"
  )
```

---

## 📦 Gem Specification

```ruby
# togglecraft.gemspec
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

  # Runtime dependencies
  spec.add_dependency 'ld-eventsource', '~> 2.2'
  spec.add_dependency 'concurrent-ruby', '~> 1.2'
  spec.add_dependency 'connection_pool', '~> 2.4'
  spec.add_dependency 'http', '~> 5.0'  # For heartbeat HTTP requests

  # Development dependencies
  spec.add_development_dependency 'rspec', '~> 3.12'
  spec.add_development_dependency 'webmock', '~> 3.19'
  spec.add_development_dependency 'simplecov', '~> 0.22'
  spec.add_development_dependency 'rubocop', '~> 1.59'
  spec.add_development_dependency 'yard', '~> 0.9'
  spec.add_development_dependency 'redis', '~> 5.0'  # For testing Redis adapter
end
```

---

## 🚀 Implementation Phases

### **Phase 1: Core Infrastructure** (Week 1-2)
1. ✅ Project setup (gemspec, Rakefile, CI)
2. ✅ Utils module (hashing, nested property access, operators)
3. ✅ Cache system (Memory adapter, TTL support)
4. ✅ Basic types/constants
5. ✅ Comprehensive test suite for utilities

### **Phase 2: Evaluation Engine** (Week 2-3)
1. ✅ Evaluator class with all flag types
2. ✅ Rule evaluation with AND/OR combinators
3. ✅ All 14 operators (including semver)
4. ✅ Percentage rollout with consistent hashing
5. ✅ Rollout stages (time-based percentage transitions)
6. ✅ Comprehensive evaluation tests

### **Phase 3: SSE Connection** (Week 3-4)
1. ✅ SSEConnection using ld-eventsource
2. ✅ Heartbeat mechanism (HTTP POST, 5min interval, 0-30s jitter)
3. ✅ CRITICAL: Zombie prevention (check SSE ready_state before heartbeat)
4. ✅ Reconnection strategy (exponential backoff → slow mode)
5. ✅ Connection state management
6. ✅ Error handling and logging

### **Phase 4: Connection Pooling** (Week 4-5)
1. ✅ SharedSSEConnection wrapper
2. ✅ ConnectionPool singleton
3. ✅ Multi-client support
4. ✅ Thread-safe connection sharing
5. ✅ Cleanup on empty pool

### **Phase 5: Main Client** (Week 5-6)
1. ✅ Client initialization and configuration
2. ✅ Integration with SSEConnection/ConnectionPool
3. ✅ Version-based architecture (SSE sends version → HTTP fetch)
4. ✅ Jitter implementation (0ms first connection, 0-1500ms updates)
5. ✅ Event system (ready, flags_updated, error, etc.)
6. ✅ Rollout stage polling (every 60s)
7. ✅ Cache integration

### **Phase 6: Advanced Features** (Week 6-7)
1. ✅ Redis cache adapter
2. ✅ Rails cache adapter
3. ✅ Custom logger integration
4. ✅ Connection pool statistics
5. ✅ Debug mode with detailed logging

### **Phase 7: Documentation & Examples** (Week 7-8)
1. ✅ Complete README with quickstart
2. ✅ API documentation (YARD)
3. ✅ Rails integration guide
4. ✅ Sidekiq integration example
5. ✅ Advanced configuration guide
6. ✅ Troubleshooting guide

### **Phase 8: Testing & Polish** (Week 8-9)
1. ✅ Complete test coverage (>90%)
2. ✅ Integration tests with mock server
3. ✅ Thread safety tests
4. ✅ Performance benchmarks
5. ✅ Security audit
6. ✅ Code quality (RuboCop)

### **Phase 9: Release Preparation** (Week 9-10)
1. ✅ CI/CD pipeline (GitHub Actions)
2. ✅ Semantic versioning
3. ✅ CHANGELOG.md
4. ✅ Security policy (SECURITY.md)
5. ✅ Contributing guidelines
6. ✅ Gem publishing to RubyGems.org

---

## 🎯 Key Differences from JavaScript SDK

### Ruby-Specific Adaptations:

1. **Naming Conventions**:
   - snake_case methods (not camelCase)
   - `enabled?` instead of `isEnabled` (Ruby convention for boolean methods)
   - `wait_for_ready` instead of `waitForReady`

2. **Configuration**:
   - Use keyword arguments: `sdk_key:` instead of positional
   - Symbols for enum values: `:memory` not `'memory'`
   - Rails.logger integration

3. **Thread Safety**:
   - `Concurrent::Map` for flags (not plain Hash)
   - `Mutex` for critical sections
   - `Concurrent::AtomicBoolean` for state

4. **Cache Adapters**:
   - Memory (default - same as JS)
   - Redis (Ruby-specific, common in Rails)
   - Rails Cache (integrates with Rails.cache)

5. **Error Handling**:
   - Log errors, return defaults (same philosophy as JS)
   - Use Ruby Logger levels (DEBUG, INFO, WARN, ERROR)

6. **Cleanup**:
   - Explicit `destroy` method (no automatic GC cleanup like JS)
   - `at_exit` hooks for graceful shutdown

---

## 🔐 Security Considerations

1. **SDK Key Protection**: Never log SDK keys
2. **Input Validation**: Sanitize context attributes before evaluation
3. **Dependency Auditing**: Use `bundle audit` regularly
4. **Secure Connections**: Enforce HTTPS for SSE and heartbeat
5. **Rate Limiting**: Respect server rate limits on heartbeat

---

## 📊 Performance Targets

- **Initial Connection**: < 100ms
- **Flag Evaluation**: < 1ms (local, cached)
- **Memory Footprint**: < 10MB for 1000 flags
- **Thread Overhead**: Minimal (2 threads: SSE + heartbeat)
- **Reconnection**: < 5s (exponential backoff)

---

## ✅ Success Criteria

1. **Functional Parity**: 100% feature parity with JavaScript SDK
2. **Test Coverage**: >90% code coverage
3. **Documentation**: Complete API docs + guides
4. **Performance**: Meets all targets
5. **Stability**: Zero memory leaks, thread-safe
6. **Ruby Ecosystem**: Follows Ruby/Rails best practices
7. **Developer Experience**: Easy to integrate, clear error messages

---

## 📝 Example README Snippet

```markdown
# ToggleCraft Ruby SDK

A lightweight, real-time feature flag SDK for Ruby applications. Thread-safe, Rails-friendly, and built for production.

## Installation

```ruby
gem 'togglecraft'
```

## Quick Start

```ruby
require 'togglecraft'

client = ToggleCraft::Client.new(sdk_key: 'your-sdk-key')
client.connect
client.wait_for_ready

if client.enabled?('new-feature', user: { id: '123' })
  # Feature enabled
end

client.destroy
```

## Rails Integration

```ruby
# config/initializers/togglecraft.rb
Rails.application.config.togglecraft = ToggleCraft::Client.new(
  sdk_key: ENV['TOGGLECRAFT_SDK_KEY'],
  cache_adapter: :rails,
  logger: Rails.logger
)
```

See [full documentation](docs/API.md) for more details.
```

---

## 🔄 JavaScript SDK Mapping Reference

| JavaScript Component | Ruby Component | Notes |
|---------------------|----------------|-------|
| `src/index.js` | `lib/togglecraft.rb` | Main entry point |
| `src/client.js` | `lib/togglecraft/client.rb` | Main client class |
| `src/sse-connection.js` | `lib/togglecraft/sse_connection.rb` | SSE connection manager |
| `src/connection-pool.js` | `lib/togglecraft/connection_pool.rb` | Connection pooling |
| `src/shared-sse-connection.js` | `lib/togglecraft/shared_sse_connection.rb` | Shared connection wrapper |
| `src/evaluator.js` | `lib/togglecraft/evaluator.rb` | Flag evaluation engine |
| `src/cache.js` | `lib/togglecraft/cache.rb` | Caching layer |
| `src/utils.js` | `lib/togglecraft/utils.rb` | Utility functions |
| `src/types.js` | `lib/togglecraft/types.rb` | Type definitions |
| `tests/*.test.js` | `spec/*_spec.rb` | Test files |
| `EventSource` (browser/eventsource) | `ld-eventsource` gem | SSE client library |
| `Map` (JS) | `Concurrent::Map` (Ruby) | Thread-safe storage |

---

## 🎯 Next Steps

The plan is **ready for implementation**. Start with **Phase 1** (Core Infrastructure) to build the foundation, then proceed sequentially through the phases.

**Recommended Order**:
1. Set up gem structure (gemspec, Rakefile, RSpec)
2. Implement Utils module (needed by all other components)
3. Build Cache system (needed by Client)
4. Create Evaluator (core logic)
5. Implement SSE connection
6. Build connection pooling
7. Integrate everything in Client class
8. Add advanced features
9. Document and test thoroughly
10. Prepare for release

Good luck! 🚀
