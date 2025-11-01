# frozen_string_literal: true

RSpec.describe ToggleCraft::CacheAdapters::MemoryAdapter do
  let(:adapter) { described_class.new }

  describe '#get' do
    it 'returns nil for non-existent keys' do
      expect(adapter.get('missing')).to be_nil
    end

    it 'returns the stored value' do
      adapter.set('key', 'value')
      expect(adapter.get('key')).to eq('value')
    end
  end

  describe '#set' do
    it 'stores a value' do
      adapter.set('key', 'value')
      expect(adapter.get('key')).to eq('value')
    end

    it 'overwrites existing values' do
      adapter.set('key', 'old')
      adapter.set('key', 'new')
      expect(adapter.get('key')).to eq('new')
    end

    it 'stores different types of values' do
      adapter.set('string', 'text')
      adapter.set('number', 123)
      adapter.set('hash', { foo: 'bar' })
      adapter.set('array', [ 1, 2, 3 ])

      expect(adapter.get('string')).to eq('text')
      expect(adapter.get('number')).to eq(123)
      expect(adapter.get('hash')).to eq({ foo: 'bar' })
      expect(adapter.get('array')).to eq([ 1, 2, 3 ])
    end
  end

  describe '#delete' do
    it 'removes a value and returns true' do
      adapter.set('key', 'value')
      result = adapter.delete('key')
      expect(result).to be true
      expect(adapter.get('key')).to be_nil
    end

    it 'returns false for non-existent keys' do
      expect(adapter.delete('missing')).to be false
    end
  end

  describe '#clear' do
    it 'removes all values' do
      adapter.set('key1', 'value1')
      adapter.set('key2', 'value2')
      adapter.set('key3', 'value3')

      adapter.clear

      expect(adapter.get('key1')).to be_nil
      expect(adapter.get('key2')).to be_nil
      expect(adapter.get('key3')).to be_nil
    end
  end

  describe '#has?' do
    it 'returns true for existing keys' do
      adapter.set('key', 'value')
      expect(adapter.has?('key')).to be true
    end

    it 'returns false for non-existent keys' do
      expect(adapter.has?('missing')).to be false
    end

    it 'returns false after deletion' do
      adapter.set('key', 'value')
      adapter.delete('key')
      expect(adapter.has?('key')).to be false
    end
  end

  describe '#keys' do
    it 'returns an empty array when no keys exist' do
      expect(adapter.keys).to eq([])
    end

    it 'returns all stored keys' do
      adapter.set('key1', 'value1')
      adapter.set('key2', 'value2')
      adapter.set('key3', 'value3')

      keys = adapter.keys
      expect(keys).to contain_exactly('key1', 'key2', 'key3')
    end

    it 'does not include deleted keys' do
      adapter.set('key1', 'value1')
      adapter.set('key2', 'value2')
      adapter.delete('key1')

      keys = adapter.keys
      expect(keys).to contain_exactly('key2')
    end
  end

  describe 'thread safety' do
    it 'handles concurrent reads and writes' do
      threads = 10.times.map do |i|
        Thread.new do
          100.times do |j|
            key = "thread_#{i}_key_#{j}"
            adapter.set(key, "value_#{j}")
            expect(adapter.get(key)).to eq("value_#{j}")
          end
        end
      end

      threads.each(&:join)

      # Verify all values were stored correctly
      expect(adapter.keys.length).to eq(1000)
    end
  end
end
