# frozen_string_literal: true

require 'concurrent'

module ToggleCraft
  module CacheAdapters
    # In-memory cache adapter using thread-safe Concurrent::Map
    # Suitable for single-process applications
    class MemoryAdapter
      def initialize
        @store = Concurrent::Map.new
      end

      # Get a value from the store
      # @param key [String] The cache key
      # @return [Object, nil] The stored value or nil
      def get(key)
        @store[key]
      end

      # Set a value in the store
      # @param key [String] The cache key
      # @param value [Object] The value to store
      def set(key, value)
        @store[key] = value
      end

      # Delete a value from the store
      # @param key [String] The cache key
      # @return [Boolean] true if deleted, false otherwise
      def delete(key)
        !@store.delete(key).nil?
      end

      # Clear all values from the store
      def clear
        @store.clear
      end

      # Check if a key exists in the store
      # @param key [String] The cache key
      # @return [Boolean]
      def has?(key)
        @store.key?(key)
      end

      # Get all keys in the store
      # @return [Array<String>]
      def keys
        @store.keys
      end
    end
  end
end
