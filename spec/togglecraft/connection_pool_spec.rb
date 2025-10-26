# frozen_string_literal: true

RSpec.describe ToggleCraft::ConnectionPool do
  let(:config) do
    {
      url: 'https://test.togglecraft.io',
      sdk_key: 'test-key-123',
      share_connection: true
    }
  end

  after do
    described_class.clear(force: true)
  end

  describe '.generate_pool_key' do
    it 'generates key from url and sdk_key' do
      key = described_class.generate_pool_key(config)
      expect(key).to eq('https://test.togglecraft.io:test-key-123')
    end

    it 'uses custom connection_pool_key if provided' do
      config_with_custom_key = config.merge(connection_pool_key: 'custom-key')
      key = described_class.generate_pool_key(config_with_custom_key)
      expect(key).to eq('custom-key')
    end

    it 'uses default URL when not provided' do
      config_without_url = { sdk_key: 'test-key' }
      key = described_class.generate_pool_key(config_without_url)
      expect(key).to eq('https://sse.togglecraft.io:test-key')
    end
  end

  describe '.get_connection' do
    it 'returns nil when share_connection is false' do
      config_no_share = config.merge(share_connection: false)
      connection = described_class.get_connection(config_no_share)
      expect(connection).to be_nil
    end

    it 'creates a new shared connection' do
      connection = described_class.get_connection(config)
      expect(connection).to be_a(ToggleCraft::SharedSSEConnection)
    end

    it 'reuses existing connection for same pool key' do
      conn1 = described_class.get_connection(config)
      conn2 = described_class.get_connection(config)
      expect(conn1).to eq(conn2)
    end

    it 'creates different connections for different pool keys' do
      config2 = config.merge(sdk_key: 'different-key')

      conn1 = described_class.get_connection(config)
      conn2 = described_class.get_connection(config2)

      expect(conn1).not_to eq(conn2)
    end

    it 'sets up empty callback to clean up connection' do
      connection = described_class.get_connection(config)

      # Trigger the empty callback
      connection.instance_variable_get(:@on_empty_callback).call

      # Connection should be removed from pool
      pool_key = described_class.generate_pool_key(config)
      expect(described_class.has_connection?(pool_key)).to be false
    end
  end

  describe '.stats' do
    it 'returns stats with no connections' do
      stats = described_class.stats
      expect(stats[:total_connections]).to eq(0)
      expect(stats[:connections]).to eq([])
    end

    it 'returns stats for existing connections' do
      described_class.get_connection(config)

      stats = described_class.stats
      expect(stats[:total_connections]).to eq(1)
      expect(stats[:connections].length).to eq(1)
      expect(stats[:connections].first[:key]).to eq('https://test.togglecraft.io:test-key-123')
    end
  end

  describe '.clear' do
    it 'clears all connections' do
      described_class.get_connection(config)
      described_class.clear

      expect(described_class.connection_count).to eq(0)
    end

    it 'force disconnects when force flag is true' do
      connection = described_class.get_connection(config)
      expect(connection).to receive(:force_disconnect)

      described_class.clear(force: true)
    end

    it 'does not force disconnect when force flag is false' do
      connection = described_class.get_connection(config)
      expect(connection).not_to receive(:force_disconnect)

      described_class.clear(force: false)
    end
  end

  describe '.connection_count' do
    it 'returns 0 with no connections' do
      expect(described_class.connection_count).to eq(0)
    end

    it 'returns count of active connections' do
      described_class.get_connection(config)
      described_class.get_connection(config.merge(sdk_key: 'key2'))

      expect(described_class.connection_count).to eq(2)
    end
  end

  describe '.total_client_count' do
    it 'returns 0 with no connections' do
      expect(described_class.total_client_count).to eq(0)
    end

    it 'returns total clients across all connections' do
      conn1 = described_class.get_connection(config)
      conn2 = described_class.get_connection(config.merge(sdk_key: 'key2'))

      # Mock client counts
      allow(conn1).to receive(:client_count).and_return(3)
      allow(conn2).to receive(:client_count).and_return(2)

      expect(described_class.total_client_count).to eq(5)
    end
  end

  describe '.has_connection?' do
    it 'returns false for non-existent pool key' do
      expect(described_class.has_connection?('missing-key')).to be false
    end

    it 'returns true for existing pool key' do
      described_class.get_connection(config)
      pool_key = described_class.generate_pool_key(config)

      expect(described_class.has_connection?(pool_key)).to be true
    end
  end

  describe '.get_connection_by_key' do
    it 'returns nil for non-existent key' do
      expect(described_class.get_connection_by_key('missing')).to be_nil
    end

    it 'returns connection for existing key' do
      connection = described_class.get_connection(config)
      pool_key = described_class.generate_pool_key(config)

      expect(described_class.get_connection_by_key(pool_key)).to eq(connection)
    end
  end

  describe '.set_debug' do
    it 'enables debug on existing connections' do
      connection = described_class.get_connection(config)
      expect(connection).to receive(:set_debug).with(true)

      described_class.set_debug(true)
    end
  end
end
