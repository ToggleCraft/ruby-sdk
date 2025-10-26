# frozen_string_literal: true

require_relative "cache_adapters/memory_adapter"

module ToggleCraft
  # Cache manager with TTL support and multiple adapters
  class Cache
    attr_reader :adapter, :default_ttl

    # Initialize the cache
    # @param adapter [Symbol, Object] The cache adapter (:memory or custom adapter instance)
    # @param ttl [Integer] Default TTL in seconds (default: 300 = 5 minutes)
    def initialize(adapter: :memory, ttl: 300)
      @default_ttl = ttl
      @adapter = case adapter
                 when :memory
                   CacheAdapters::MemoryAdapter.new
                 else
                   adapter
                 end
      @cleanup_thread = nil
      start_cleanup
    end

    # Get a value from cache
    # Returns nil if key doesn't exist or is expired
    # @param key [String] The cache key
    # @return [Object, nil] The cached value or nil
    def get(key)
      entry = @adapter.get(key)
      return nil unless entry
      return nil if expired?(entry)

      entry[:value]
    end

    # Set a value in cache with optional TTL override
    # @param key [String] The cache key
    # @param value [Object] The value to cache
    # @param ttl [Integer, nil] Optional TTL override in seconds
    def set(key, value, ttl: nil)
      entry = {
        value: value,
        timestamp: Time.now.to_f,
        ttl: ttl || @default_ttl
      }
      @adapter.set(key, entry)
    end

    # Delete a value from cache
    # @param key [String] The cache key
    # @return [Boolean] true if deleted, false otherwise
    def delete(key)
      @adapter.delete(key)
    end

    # Clear all cache entries
    def clear
      @adapter.clear
    end

    # Check if a key exists in cache (and is not expired)
    # @param key [String] The cache key
    # @return [Boolean]
    def has?(key)
      entry = @adapter.get(key)
      return false unless entry
      return false if expired?(entry)

      true
    end

    # Delete all keys matching a prefix
    # @param prefix [String] The prefix to match
    def clear_by_prefix(prefix)
      keys_to_delete = @adapter.keys.select { |key| key.start_with?(prefix) }
      keys_to_delete.each { |key| delete(key) }
    end

    # Get all cached flags (non-expired)
    # @return [Hash] Hash of flag_key => flag_data
    def all_flags
      flags = {}
      @adapter.keys.each do |key|
        next unless key.start_with?("flag:")

        flag_key = key.sub("flag:", "")
        value = get(key)
        flags[flag_key] = value if value
      end
      flags
    end

    # Store all flags at once
    # @param flags [Hash] Hash of flag_key => flag_data
    # @param ttl [Integer, nil] Optional TTL override
    def set_all_flags(flags, ttl: nil)
      flags.each do |flag_key, flag_data|
        set("flag:#{flag_key}", flag_data, ttl: ttl)
      end
    end

    # Clean up resources and stop background cleanup
    def destroy
      stop_cleanup
      clear
    end

    private

    # Check if an entry is expired
    # @param entry [Hash] The cache entry
    # @return [Boolean]
    def expired?(entry)
      return false unless entry[:timestamp] && entry[:ttl]

      Time.now.to_f - entry[:timestamp] > entry[:ttl]
    end

    # Start periodic cleanup of expired entries
    def start_cleanup
      return if @cleanup_thread

      @cleanup_thread = Thread.new do
        loop do
          sleep 60 # Run cleanup every minute
          cleanup_expired
        rescue StandardError => e
          warn "[ToggleCraft Cache] Cleanup thread error: #{e.message}"
        end
      end
      @cleanup_thread.abort_on_exception = false
    end

    # Clean up expired entries
    def cleanup_expired
      @adapter.keys.each do |key|
        entry = @adapter.get(key)
        delete(key) if entry && expired?(entry)
      end
    end

    # Stop the cleanup thread
    def stop_cleanup
      return unless @cleanup_thread

      @cleanup_thread.kill
      @cleanup_thread = nil
    end
  end
end
