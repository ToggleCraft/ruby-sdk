# frozen_string_literal: true

require 'cgi'
require 'http'
require 'json'

module ToggleCraft
  # SSE (Server-Sent Events) connection manager
  # Manages persistent connection to ToggleCraft SSE server with heartbeat
  class SSEConnection
    attr_reader :url, :sdk_key, :connected, :connection_id

    # Initialize SSE connection
    # @param url [String] SSE endpoint URL
    # @param sdk_key [String] SDK key for authentication
    # @param options [Hash] Connection options
    def initialize(url:, sdk_key:, **options)
      @url = url.sub(%r{/cable$}, '') # Remove /cable if present
      @sdk_key = sdk_key
      @options = {
        reconnect_interval: 1,
        max_reconnect_interval: 30,
        max_reconnect_attempts: 10,
        slow_reconnect_interval: 60,
        heartbeat_domain: 'https://togglecraft.io',
        heartbeat_interval: 300, # 5 minutes
        debug: false
      }.merge(options)

      @connected = false
      @connection_id = nil
      @reconnect_attempts = 0
      @should_reconnect = true

      # Callbacks
      @on_message = options[:on_message] || proc { }
      @on_connect = options[:on_connect] || proc { }
      @on_disconnect = options[:on_disconnect] || proc { }
      @on_error = options[:on_error] || proc { }

      # Threads
      @connection_thread = nil
      @heartbeat_thread = nil
      @heartbeat_timer = nil
    end

    # Connect to SSE server
    # @return [void]
    def connect
      return if @connected

      @should_reconnect = true
      start_connection
    end

    # Disconnect from SSE server
    # @return [void]
    def disconnect
      log 'Disconnecting'
      @should_reconnect = false
      @connection_id = nil
      stop_heartbeat
      stop_connection
      @connected = false
    end

    # Reconnect to SSE server
    # @return [void]
    def reconnect
      disconnect
      @should_reconnect = true
      @reconnect_attempts = 0
      connect
    end

    # Check if connected to SSE server
    # @return [Boolean]
    def connected?
      @connected
    end

    private

    # Start SSE connection in background thread
    def start_connection
      @connection_thread = Thread.new do
        connect_sse
      rescue StandardError => e
        log "Connection error: #{e.message}"
        handle_error(e)
        handle_disconnection
      end
      @connection_thread.abort_on_exception = false
    end

    # Stop connection thread
    def stop_connection
      return unless @connection_thread

      @connection_thread.kill if @connection_thread.alive?
      @connection_thread = nil
    end

    # Connect to SSE server using HTTP streaming
    def connect_sse
      # Build SSE URL with channel identifier
      channel_identifier = JSON.generate({
                                           channel: 'FlagsChannel',
                                           sdk_key: @sdk_key
                                         })

      sse_url = "#{@url}/events?identifier=#{CGI.escape(channel_identifier)}"
      log "Connecting to #{sse_url}"

      # Don't use block form - open connection and keep reference
      response = HTTP.timeout(connect: 10, read: 300)
                     .headers('Accept' => 'text/event-stream')
                     .get(sse_url)

      raise "HTTP #{response.status}: #{response.status.reason}" unless response.status.success?

      @connected = true
      @reconnect_attempts = 0
      @on_connect.call
      start_heartbeat

      # Read SSE stream using readpartial (body.each doesn't work properly)
      buffer = ''
      loop do
        chunk = response.body.readpartial
        break unless chunk # Connection closed

        buffer += chunk

        # Process complete SSE messages (ending with \n\n)
        while buffer.include?("\n\n")
          message, buffer = buffer.split("\n\n", 2)
          process_sse_message(message)
        end
      end
    rescue StandardError => e
      log "SSE error: #{e.message}"
      raise
    end

    # Process SSE message
    # @param message [String] Raw SSE message
    def process_sse_message(message)
      return if message.strip.empty?

      # Parse SSE format: "event: type\ndata: {...}"
      lines = message.split("\n")
      event_type = nil
      data = nil

      lines.each do |line|
        if line.start_with?('event:')
          event_type = line.sub('event:', '').strip
        elsif line.start_with?('data:')
          data = line.sub('data:', '').strip
        end
      end

      return unless data

      begin
        parsed_data = JSON.parse(data, symbolize_names: true)

        # Extract connection ID from server messages
        if parsed_data[:connection_id] && @connection_id != parsed_data[:connection_id]
          log "Connection ID received: #{parsed_data[:connection_id]}"
          @connection_id = parsed_data[:connection_id]
        end

        @on_message.call(parsed_data)
      rescue JSON::ParserError => e
        log "Failed to parse SSE data: #{e.message}"
      end
    end

    # Handle disconnection and schedule reconnection
    def handle_disconnection
      return unless @connected

      @connected = false
      @connection_id = nil
      stop_heartbeat
      @on_disconnect.call

      schedule_reconnection if @should_reconnect
    end

    # Handle errors
    # @param error [Exception] The error that occurred
    def handle_error(error)
      @on_error.call(error)
    end

    # Schedule reconnection with exponential backoff
    def schedule_reconnection
      # Hybrid approach: switch to slow mode after max attempts
      if @reconnect_attempts >= @options[:max_reconnect_attempts]
        interval = @options[:slow_reconnect_interval]
        log "Max fast reconnection attempts reached, switching to slow mode (every #{interval}s)"
      else
        @reconnect_attempts += 1
        interval = [ @options[:reconnect_interval] * (2**(@reconnect_attempts - 1)),
                    @options[:max_reconnect_interval] ].min
        log "Scheduling reconnection attempt #{@reconnect_attempts}/" \
            "#{@options[:max_reconnect_attempts]} in #{interval}s"
      end

      Thread.new do
        sleep interval
        connect if @should_reconnect
      rescue StandardError => e
        log "Reconnection failed: #{e.message}"
      end
    end

    # Start heartbeat timer
    def start_heartbeat
      stop_heartbeat # Clear any existing timer

      @heartbeat_timer = Thread.new do
        loop do
          break unless @connected  # Exit loop if disconnected

          sleep @options[:heartbeat_interval]

          # Add random jitter (0-30 seconds)
          jitter = rand(0..30)
          sleep jitter

          send_heartbeat if @connected
        end
        log 'Heartbeat thread exiting'
      rescue StandardError => e
        log "Heartbeat thread error: #{e.message}"
      end

      @heartbeat_timer.abort_on_exception = false
      log "Heartbeat started (interval: #{@options[:heartbeat_interval]}s with 0-30s jitter)"
    end

    # Stop heartbeat timer
    def stop_heartbeat
      return unless @heartbeat_timer

      @heartbeat_timer.kill if @heartbeat_timer.alive?
      @heartbeat_timer = nil
      log 'Heartbeat stopped'
    end

    # Send heartbeat via HTTP POST
    # CRITICAL: Only send when connection is actually established
    def send_heartbeat
      unless @connected
        log 'Skipping heartbeat - not connected'
        return
      end

      unless @connection_id
        log 'Skipping heartbeat - connection ID not yet received'
        return
      end

      begin
        # Heartbeat always goes to production API (hardcoded)
        heartbeat_url = "https://togglecraft.io/api/v1/heartbeat"
        log "Sending heartbeat to #{heartbeat_url}"

        response = HTTP.timeout(10)
                       .headers(
                         'Content-Type' => 'application/json',
                         'X-SDK-Key' => @sdk_key,
                         'X-Connection-ID' => @connection_id
                       )
                       .post(heartbeat_url)

        if response.status.success?
          data = JSON.parse(response.body.to_s)
          log "Heartbeat successful: #{data}"
        elsif response.status.code == 404
          # Connection not found on server - reconnect
          log 'Connection not found on server, disconnecting and reconnecting'

          # CRITICAL: Don't call disconnect from within heartbeat thread!
          # disconnect calls stop_heartbeat which would kill THIS thread
          # before we can schedule reconnection.
          @connected = false
          @connection_id = nil
          stop_connection

          @should_reconnect = true
          @reconnect_attempts = 0  # Reset attempts for clean reconnection

          # Stop heartbeat thread safely (will exit naturally on next iteration)
          # Don't kill the thread we're running in!

          schedule_reconnection
        else
          log "Heartbeat failed: #{response.status}"
        end
      rescue StandardError => e
        log "Heartbeat request failed: #{e.message}"
        # Don't disconnect on heartbeat failure - might be temporary network issue
      end
    end

    # Log debug messages
    # @param message [String] Message to log
    def log(message)
      return unless @options[:debug]

      puts "[ToggleCraft SSE] #{message}"
    end
  end
end
