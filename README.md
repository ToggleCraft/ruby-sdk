# ToggleCraft Ruby SDK

A lightweight, real-time feature flag SDK for Ruby applications. Thread-safe, Rails-friendly, and built for production.

## 🎉 Implementation Status

### ✅ Phase 1: Core Infrastructure (COMPLETE)
- [x] Gem structure (gemspec, Rakefile, Gemfile)
- [x] RSpec testing framework with SimpleCov
- [x] `ToggleCraft::Utils` module with all 14 operators
- [x] `ToggleCraft::CacheAdapters::MemoryAdapter` (thread-safe)
- [x] `ToggleCraft::Cache` with TTL support and automatic cleanup

### ✅ Phase 2: Evaluation Engine (COMPLETE)
- [x] `ToggleCraft::Evaluator` with all flag types:
  - Boolean flags with targeting rules
  - Multivariate flags with weighted distribution
  - Percentage rollouts with consistent hashing
- [x] Rollout stages (time-based percentage transitions)
- [x] Rule evaluation with AND/OR combinators
- [x] All 14 operators (equals, not_equals, contains, in, gt, gte, lt, lte, between, regex, semver_*)

### 📊 Test Coverage
- **162 examples, 0 failures**
- **95.34% code coverage** (266/279 lines)
- Comprehensive test suite covering all edge cases

## 🏗️ Architecture

```
lib/
├── togglecraft.rb                          # Main entry point
└── togglecraft/
    ├── version.rb                          # VERSION constant
    ├── utils.rb                            # Utility functions (198 lines)
    ├── cache.rb                            # Cache manager (159 lines)
    ├── cache_adapters/
    │   └── memory_adapter.rb               # Thread-safe memory storage (54 lines)
    └── evaluator.rb                        # Flag evaluation engine (309 lines)

spec/
├── spec_helper.rb                          # RSpec configuration
└── togglecraft/
    ├── utils_spec.rb                       # 84 examples
    ├── cache/
    │   └── memory_adapter_spec.rb          # 15 examples
    ├── cache_spec.rb                       # 28 examples
    └── evaluator_spec.rb                   # 35 examples
```

**Total Implementation**: ~720 lines of production code, ~1200 lines of tests

## 🚀 Current Capabilities

### Utils Module
```ruby
# Consistent hashing (0-100)
ToggleCraft::Utils.hash_key("user-123:feature-flag") # => 42

# Nested property access
context = { user: { profile: { name: "John" } } }
ToggleCraft::Utils.get_nested_property(context, "user.profile.name") # => "John"

# Semantic version comparison
ToggleCraft::Utils.compare_semver("2.1.0", "2.0.5") # => 1

# All 14 operators supported
ToggleCraft::Utils.evaluate_operator("admin", "in", ["admin", "superuser"]) # => true
ToggleCraft::Utils.evaluate_operator("2.1.0", "semver_gt", ["2.0.0"]) # => true
```

### Cache System
```ruby
# Create cache with TTL
cache = ToggleCraft::Cache.new(ttl: 300) # 5 minutes

# Store and retrieve values
cache.set("key", "value")
cache.get("key") # => "value"

# Flag-specific operations
cache.set_all_flags({ "feature1" => { enabled: true } })
cache.all_flags # => { "feature1" => { enabled: true } }

# Automatic expiration and cleanup
cache.set("temp", "data", ttl: 60)
sleep 61
cache.get("temp") # => nil

# Thread-safe operations
cache.destroy # Clean up resources
```

### Evaluator
```ruby
evaluator = ToggleCraft::Evaluator.new

# Update flags
evaluator.update_flags({
  "new-feature" => {
    type: "boolean",
    enabled: true,
    value: true,
    rules: [
      {
        conditions: [
          { attribute: "user.plan", operator: "equals", values: ["premium"] }
        ],
        value: true
      }
    ]
  },
  "ab-test" => {
    type: "multivariate",
    enabled: true,
    default_variant: "control",
    weights: { "control" => 50, "variant-a" => 30, "variant-b" => 20 }
  },
  "gradual-rollout" => {
    type: "percentage",
    enabled: true,
    percentage: 25,
    rollout_stages: [
      {
        percentage: 50,
        start_at: Time.now.iso8601,
        end_at: (Time.now + 86400).iso8601
      }
    ]
  }
})

# Evaluate flags
context = { user: { id: "123", plan: "premium" } }

evaluator.evaluate_boolean("new-feature", context) # => true
evaluator.evaluate_multivariate("ab-test", context) # => "control" (consistent)
evaluator.evaluate_percentage("gradual-rollout", context) # => true/false (based on hash)
```

## 🧪 Running Tests

```bash
# Run all tests
bundle exec rspec

# Run with documentation format
bundle exec rspec --format documentation

# Run specific test file
bundle exec rspec spec/togglecraft/evaluator_spec.rb

# Check coverage
open coverage/index.html
```

## 📈 Next Steps (Phase 3)

The next phase will implement:
- [ ] SSE connection management
- [ ] Heartbeat mechanism (HTTP POST every 5 min with jitter)
- [ ] Reconnection strategy (exponential backoff → slow mode)
- [ ] Connection pooling (SharedSSEConnection)
- [ ] Main Client class integration

## 🎯 Key Features Implemented

### Thread Safety
- `Concurrent::Map` for flags storage
- Thread-safe cache operations
- Safe for use in Puma, Sidekiq, and other multi-threaded environments

### Evaluation Accuracy
- Consistent hashing ensures same user gets same result
- Percentage distribution tested with 100 users for statistical accuracy
- Rollout stages support time-based transitions

### Rule Evaluation
- AND/OR combinators with early exit optimization
- 14 operators covering all common use cases
- Case-insensitive string comparisons
- Semantic versioning support

### Performance
- Local evaluation (no network calls during evaluation)
- Cache with automatic TTL expiration
- Lightweight memory footprint

## 📝 Requirements

- **Ruby 3.0+**
- Dependencies:
  - `concurrent-ruby` (~> 1.2) - Thread-safe data structures
  - `http` (~> 5.0) - HTTP client for API requests

## 📄 License

MIT

---

**Status**: Phases 1-2 Complete ✅ | 162 Tests Passing ✅ | 95.34% Coverage ✅
