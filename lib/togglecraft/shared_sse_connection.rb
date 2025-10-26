# frozen_string_literal: true

module ToggleCraft
  # Shared SSE connection wrapper
  # Manages a single SSE connection that can be shared by multiple SDK clients
  class SharedSSEConnection
    attr_reader :pool_key

    def initialize(config, pool_key)
      @config = config
      @pool_key = pool_key
      @clients = Concurrent::Set.new
      @connection = nil
      @last_payload = nil
      @is_connecting = Concurrent::AtomicBoolean.new(false)
      @connection_promise = nil
      @debug = config[:debug] || false
      @on_empty_callback = nil
      @mutex = Mutex.new
    end

    # Add a client to this shared connection
    # @param client [Object] The ToggleCraftClient instance
    # @return [void]
    def add_client(client)
      log "Adding client to shared connection (#{@clients.size + 1} total clients)"
      @clients.add(client)

      # If connection is already established, simulate initialization for new client
      return unless connected? && @last_payload

      log 'Connection already established - simulating initialization for new client'

      # Simulate connection event
      client.handle_connect if client.respond_to?(:handle_connect)

      # Send cached flags
      client.handle_flags_update(@last_payload) if client.respond_to?(:handle_flags_update)
    end

    # Remove a client from this shared connection
    # @param client [Object] The ToggleCraftClient instance
    # @return [void]
    def remove_client(client)
      log "Removing client from shared connection (#{@clients.size - 1} remaining)"
      @clients.delete(client)

      # If no more clients, clean up the connection
      return unless @clients.empty?

      log 'No more clients, closing shared connection'
      cleanup
      @on_empty_callback&.call
    end

    # Connect to the SSE server
    # @param client_to_add [Object, nil] Optional client to add when connecting
    # @return [void]
    def connect(client_to_add = nil)
      # If already connecting, wait for completion
      if @is_connecting.value
        log 'Connection already in progress, waiting...'
        # Just add the client, connection will complete
        add_client(client_to_add) if client_to_add
        return
      end

      # If already connected, just add the client
      if connected?
        log 'Already connected'
        add_client(client_to_add) if client_to_add
        return
      end

      @is_connecting.make_true

      begin
        create_connection
        add_client(client_to_add) if client_to_add
      ensure
        @is_connecting.make_false
      end
    end

    # Disconnect from the SSE server
    # @return [void]
    def disconnect
      log 'Disconnect called on shared connection'
      @connection&.disconnect
    end

    # Force disconnect (used by pool cleanup)
    # @return [void]
    def force_disconnect
      log 'Force disconnecting shared connection'
      @connection&.disconnect
      @clients.clear
    end

    # Reconnect to the SSE server
    # @return [void]
    def reconnect
      log 'Reconnecting shared connection'

      # Notify all clients about reconnection
      @clients.each do |client|
        client.emit(:reconnecting) if client.respond_to?(:emit)
      end

      if @connection
        @connection.reconnect
      else
        connect
      end
    end

    # Check if connected
    # @return [Boolean]
    def connected?
      @connection&.connected?
    end

    # Get the number of connected clients
    # @return [Integer]
    def client_count
      @clients.size
    end

    # Set callback for when connection becomes empty
    # @param callback [Proc] Callback to invoke
    # @return [void]
    def on_empty(&callback)
      @on_empty_callback = callback
    end

    # Enable or disable debug logging
    # @param enabled [Boolean]
    # @return [void]
    def set_debug(enabled)
      @debug = enabled
      return unless @connection

      @connection.instance_variable_set(:@options,
                                        @connection.instance_variable_get(:@options).merge(debug: enabled))
    end

    private

    # Create the actual SSE connection
    # @return [void]
    def create_connection
      log 'Creating new SSE connection'

      @connection = SSEConnection.new(
        url: @config[:url],
        sdk_key: @config[:sdk_key],
        reconnect_interval: @config[:reconnect_interval],
        max_reconnect_interval: @config[:max_reconnect_interval],
        max_reconnect_attempts: @config[:max_reconnect_attempts],
        slow_reconnect_interval: @config[:slow_reconnect_interval],
        heartbeat_domain: @config[:heartbeat_domain],
        debug: @debug,
        on_message: method(:handle_message),
        on_connect: method(:handle_connect),
        on_disconnect: method(:handle_disconnect),
        on_error: method(:handle_error)
      )

      @connection.connect
    end

    # Handle incoming messages from SSE
    # @param payload [Hash] Message payload
    # @return [void]
    def handle_message(payload)
      log "Broadcasting message to #{@clients.size} clients"

      # Cache the last payload for new clients
      @last_payload = payload if payload[:flags]

      # Broadcast to all connected clients
      @clients.each do |client|
        next unless client.respond_to?(:handle_flags_update)

        begin
          client.handle_flags_update(payload)
        rescue StandardError => e
          warn "Error handling flags update in client: #{e.message}"
        end
      end
    end

    # Handle SSE connection
    # @return [void]
    def handle_connect
      log 'SSE connected'

      # Notify all clients
      @clients.each do |client|
        next unless client.respond_to?(:handle_connect)

        begin
          client.handle_connect
        rescue StandardError => e
          warn "Error handling connect in client: #{e.message}"
        end
      end
    end

    # Handle SSE disconnection
    # @return [void]
    def handle_disconnect
      log 'SSE disconnected'

      # Notify all clients
      @clients.each do |client|
        next unless client.respond_to?(:handle_disconnect)

        begin
          client.handle_disconnect
        rescue StandardError => e
          warn "Error handling disconnect in client: #{e.message}"
        end
      end
    end

    # Handle SSE errors
    # @param error [Exception] Error that occurred
    # @return [void]
    def handle_error(error)
      log "SSE error: #{error.message}"

      # Broadcast error to all clients
      @clients.each do |client|
        next unless client.respond_to?(:handle_error)

        begin
          client.handle_error(error)
        rescue StandardError => e
          warn "Error handling error in client: #{e.message}"
        end
      end
    end

    # Clean up resources
    # @return [void]
    def cleanup
      log 'Cleaning up shared connection'

      @connection&.disconnect
      @connection = nil
      @last_payload = nil
      @is_connecting.make_false
      @connection_promise = nil
    end

    # Log debug messages
    # @param message [String] Message to log
    # @return [void]
    def log(message)
      return unless @debug

      puts "[ToggleCraft SharedSSEConnection #{@pool_key}] #{message}"
    end
  end
end
