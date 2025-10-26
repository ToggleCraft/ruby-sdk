# frozen_string_literal: true

module ToggleCraft
  module Utils
    # Operators supported for rule evaluation
    OPERATORS = %w[
      equals not_equals contains not_contains starts_with ends_with
      in not_in gt gte lt lte between regex
      semver_eq semver_gt semver_gte semver_lt semver_lte
    ].freeze

    # Consistent hashing for percentage rollouts
    # Returns a value between 0 and 100
    # Mirrors the JavaScript implementation exactly for consistency
    #
    # @param key [String] The key to hash
    # @return [Integer] A value between 0 and 100
    def self.hash_key(key)
      hash = 0
      key.to_s.each_char do |char|
        hash = ((hash << 5) - hash) + char.ord
        hash = hash & hash # Convert to 32-bit integer
      end
      hash.abs % 100
    end

    # Deep get a nested property from a hash using dot notation
    # Supports both string and symbol keys
    #
    # @param obj [Hash] The hash to query
    # @param path [String] The path to the property (e.g., "user.email")
    # @return [Object, nil] The value at the path or nil
    def self.get_nested_property(obj, path)
      return nil unless obj && path
      return nil if path.to_s.strip.empty?

      keys = path.to_s.split(".")
      current = obj

      keys.each do |key|
        return nil if current.nil?

        # Try both symbol and string keys
        current = current[key.to_sym] || current[key.to_s]
      end

      current
    end

    # Compare semantic versions
    # Returns -1 if version1 < version2, 0 if equal, 1 if version1 > version2
    #
    # @param version1 [String] First version
    # @param version2 [String] Second version
    # @return [Integer] -1, 0, or 1
    def self.compare_semver(version1, version2)
      v1_parts = version1.to_s.split(".").map(&:to_i)
      v2_parts = version2.to_s.split(".").map(&:to_i)

      3.times do |i|
        part1 = v1_parts[i] || 0
        part2 = v2_parts[i] || 0

        return 1 if part1 > part2
        return -1 if part1 < part2
      end

      0
    end

    # Generate random jitter delay to prevent thundering herd
    # When many clients receive a version update simultaneously, jitter ensures
    # they don't all fetch the new version at exactly the same time
    #
    # @param max_jitter_ms [Integer] Maximum jitter in milliseconds
    # @return [Integer] Random delay between 0 and max_jitter_ms
    def self.generate_jitter(max_jitter_ms = 1500)
      rand(0..max_jitter_ms)
    end

    # Create a unique key for caching based on flag and context
    #
    # @param flag_key [String] The flag key
    # @param context [Hash] The evaluation context
    # @return [String] A unique cache key
    def self.create_cache_key(flag_key, context)
      user_id = context.dig(:user, :id) || context.dig(:user, :email) || "anonymous"
      "#{flag_key}:#{user_id}"
    end

    # Evaluate a condition operator
    # Supports 14 different operators for flexible targeting rules
    #
    # @param attribute_value [Object] The actual value from context
    # @param operator [String] The operator to use
    # @param condition_values [Array] The values to compare against
    # @return [Boolean] Whether the condition passes
    def self.evaluate_operator(attribute_value, operator, condition_values)
      # Handle nil/null values
      if attribute_value.nil?
        return %w[not_equals not_in].include?(operator)
      end

      first_value = condition_values[0]
      attribute_str = attribute_value.to_s.downcase
      value_str = first_value.to_s.downcase

      case operator
      when "equals"
        attribute_str == value_str

      when "not_equals"
        attribute_str != value_str

      when "contains"
        attribute_str.include?(value_str)

      when "not_contains"
        !attribute_str.include?(value_str)

      when "starts_with"
        attribute_str.start_with?(value_str)

      when "ends_with"
        attribute_str.end_with?(value_str)

      when "in"
        condition_values.any? { |v| v.to_s.downcase == attribute_str }

      when "not_in"
        !condition_values.any? { |v| v.to_s.downcase == attribute_str }

      when "gt"
        attribute_value.to_f > first_value.to_f

      when "gte"
        attribute_value.to_f >= first_value.to_f

      when "lt"
        attribute_value.to_f < first_value.to_f

      when "lte"
        attribute_value.to_f <= first_value.to_f

      when "between"
        return false if condition_values.length < 2

        num = attribute_value.to_f
        num >= condition_values[0].to_f && num <= condition_values[1].to_f

      when "regex"
        begin
          regex = Regexp.new(first_value.to_s)
          regex.match?(attribute_value.to_s)
        rescue RegexpError
          false
        end

      when "semver_eq"
        compare_semver(attribute_value, first_value) == 0

      when "semver_gt"
        compare_semver(attribute_value, first_value) > 0

      when "semver_gte"
        compare_semver(attribute_value, first_value) >= 0

      when "semver_lt"
        compare_semver(attribute_value, first_value) < 0

      when "semver_lte"
        compare_semver(attribute_value, first_value) <= 0

      else
        # Unknown operator - log warning and return false
        warn "[ToggleCraft] Unknown operator: #{operator}"
        false
      end
    end
  end
end
