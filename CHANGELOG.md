# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.0] - 2025-10-26

### Added

**Core Features:**
- Real-time feature flag evaluation with Server-Sent Events (SSE)
- Three flag types: boolean, multivariate, and percentage rollout
- Advanced targeting rules with 14 operators (equals, contains, regex, semver, etc.)
- Scheduled rollout stages with automatic percentage transitions
- Local flag evaluation for zero-latency performance
- Smart caching with TTL support (memory adapter included)
- Thread-safe connection pooling for multi-client efficiency
- Event system for real-time updates (ready, flags_updated, disconnected, error, reconnecting, rollout_stage_changed)

**Client Features:**
- `Client#enabled?` - Boolean flag evaluation
- `Client#variant` - Multivariate flag evaluation with weighted distribution
- `Client#in_percentage?` - Percentage rollout evaluation with consistent hashing
- `Client#wait_for_ready` - Synchronous initialization support
- `Client#on`/`once`/`off` - Event listener management
- Automatic reconnection with exponential backoff and hybrid strategy
- Graceful degradation with default values

**Connection Management:**
- Shared SSE connection pooling (default)
- Dedicated SSE connections (opt-in)
- Heartbeat mechanism with jitter (0-30s) to prevent thundering herd
- Zombie connection prevention (critical for billing accuracy)
- Automatic reconnection with exponential backoff
- Hybrid reconnection strategy (fast mode → slow mode)

**Developer Experience:**
- Comprehensive RSpec test suite (375 tests, 87.36% coverage)
- Full YARD documentation
- Thread-safe for Puma, Sidekiq, and multi-threaded environments
- Rails-friendly with initializer examples
- Zero-build philosophy compatibility
- Debug logging support

**Documentation:**
- Complete README with quick start guide
- API reference documentation
- Advanced configuration guide
- Framework integration examples (Rails, Sidekiq)
- Troubleshooting guide
- Security policy (SECURITY.md)
- Publishing guide (PUBLISHING.md)

### Technical Highlights

- **Zombie Connection Prevention:** Heartbeat only sent when SSE connection is actually open, preventing billing for dead connections
- **Consistent Hashing:** Same user always gets same variant/percentage result across all SDKs
- **Jitter Support:** Version update fetching includes configurable jitter (default 1500ms) to prevent thundering herd
- **Thread Safety:** Uses `Concurrent::Map`, `Concurrent::AtomicBoolean`, and proper mutex locking throughout
- **Connection Pooling:** Multiple clients can share a single SSE connection for efficiency
- **Rollout Stage Polling:** Automatic detection of scheduled percentage increases (every 60s, configurable)

### Dependencies

**Runtime:**
- `concurrent-ruby` ~> 1.2 (thread-safe data structures)
- `http` ~> 5.0 (HTTP client for SSE and heartbeat)

**Development:**
- `rspec` ~> 3.12 (testing framework)
- `rubocop` ~> 1.59 (linting)
- `simplecov` ~> 0.22 (code coverage)
- `webmock` ~> 3.19 (HTTP mocking)

### Requirements

- Ruby 3.0 or higher
- Compatible with Rails 6.0+, Sinatra, Hanami, and standalone Ruby applications

### Performance

- **Zero-latency local evaluation:** All flag evaluation happens locally after initial SSE connection
- **Minimal bandwidth:** Only flag changes trigger SSE messages
- **Efficient connection pooling:** Share one SSE connection across multiple client instances
- **Smart caching:** Reduces server load with configurable TTL

### Security

- MFA required for RubyGems publishing (`rubygems_mfa_required: true`)
- No credentials in code (SDK key passed at initialization)
- HTTPS-only connections (enforced)
- Security policy documented in SECURITY.md

---

## [Unreleased]

### Planned Features

## [1.0.4] - 2025-10-31

### Fixed
- **Critical:** Fixed SSE reconnection failure when heartbeat receives 404 response
  - Heartbeat thread would terminate itself before scheduling reconnection
  - Added graceful thread exit when connection is marked as disconnected
  - Reset reconnection attempts for clean retry on 404 response
  - Prevents permanent connection loss when server detects stale connections

## [1.0.3] - 2025-10-31

### Fixed
- Fixed evaluation cache not clearing on flag updates
  - Cache now properly invalidates when flags are updated via SSE
  - Ensures clients always evaluate with latest flag configuration

## [1.0.2] - 2025-10-30

### Fixed
- Hardcoded production API URLs to prevent configuration issues
  - Removed `heartbeat_domain` override that could cause misrouting
  - Heartbeat requests now always go to correct production endpoint

## [1.0.1] - 2025-10-26

### Fixed
- Fixed SSE streaming connection handling
- Fixed string key handling in flag evaluation
  - Properly handles both symbol and string keys
  - Consistent key normalization across all methods
- Redis cache adapter
- Custom cache adapter support
- Additional targeting operators
- Metrics and analytics integration

---

[1.0.0]: https://github.com/togglecraft/ruby-sdk/releases/tag/v1.0.0
