# frozen_string_literal: true

module ToggleCraft
  # Connection pool manager for SSE connections
  # Ensures that multiple SDK instances can share the same SSE connection
  class ConnectionPool
    class << self
      # Get the connections map
      # @return [Concurrent::Map]
      def connections
        @connections ||= Concurrent::Map.new
      end

      # Get or create a shared connection
      # @param config [Hash] Client configuration
      # @return [SharedSSEConnection, nil] Shared connection instance or nil if sharing disabled
      def get_connection(config)
        # If connection sharing is disabled, return nil to create a dedicated connection
        unless config[:share_connection]
          log "Connection sharing disabled for this client"
          return nil
        end

        pool_key = generate_pool_key(config)
        log "Getting connection for pool key: #{pool_key}"

        # Check if connection already exists
        connection = connections[pool_key]

        if connection
          log "Reusing existing connection for #{pool_key} (#{connection.client_count} clients)"
        else
          # Create new shared SSE connection
          log "Creating new shared SSE connection for #{pool_key}"
          connection = SharedSSEConnection.new(config, pool_key)
          connections[pool_key] = connection

          # Set up cleanup when connection has no more clients
          connection.on_empty do
            log "Removing empty connection for #{pool_key}"
            connections.delete(pool_key)
          end
        end

        connection
      end

      # Generate a pool key from configuration
      # @param config [Hash] Client configuration
      # @return [String] Pool key for the connection
      def generate_pool_key(config)
        # Allow custom pool key for advanced users
        return config[:connection_pool_key] if config[:connection_pool_key]

        # Generate key from connection parameters
        url = config[:url] || "https://sse.togglecraft.io"
        sdk_key = config[:sdk_key]
        "#{url}:#{sdk_key}"
      end

      # Get statistics about the connection pool
      # @return [Hash] Pool statistics
      def stats
        conn_stats = []
        connections.each do |key, conn|
          conn_stats << {
            key: key,
            client_count: conn.client_count,
            connected: conn.connected?
          }
        end

        {
          total_connections: connections.size,
          connections: conn_stats
        }
      end

      # Clear all connections
      # @param force [Boolean] Force disconnect all connections
      # @return [void]
      def clear(force: false)
        connections.each_value(&:force_disconnect) if force
        connections.clear
      end

      # Enable or disable debug logging
      # @param enabled [Boolean]
      # @return [void]
      def set_debug(enabled)
        @debug = enabled
        # Also enable debug on existing connections
        connections.each_value { |conn| conn.set_debug(enabled) }
      end

      # Get the number of active connections
      # @return [Integer]
      def connection_count
        connections.size
      end

      # Get the total number of clients across all connections
      # @return [Integer]
      def total_client_count
        connections.values.sum(&:client_count)
      end

      # Check if a specific pool key has an active connection
      # @param pool_key [String]
      # @return [Boolean]
      def has_connection?(pool_key)
        connections.key?(pool_key)
      end

      # Get connection by pool key (for testing/debugging)
      # @param pool_key [String]
      # @return [SharedSSEConnection, nil]
      def get_connection_by_key(pool_key)
        connections[pool_key]
      end

      private

      # Log debug messages
      # @param message [String] Message to log
      # @return [void]
      def log(message)
        return unless @debug

        puts "[ToggleCraft ConnectionPool] #{message}"
      end
    end
  end
end
