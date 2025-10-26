# frozen_string_literal: true

require 'securerandom'

module ToggleCraft
  # Flag evaluation engine for ToggleCraft Ruby SDK
  # Evaluates boolean, multivariate, and percentage flags based on rules and context
  class Evaluator
    def initialize
      @flags = Concurrent::Map.new
    end

    # Update the flags data
    # @param flags [Hash] The flags payload
    def update_flags(flags)
      @flags.clear
      flags&.each { |key, value| @flags[key] = value }
    end

    # Evaluate a boolean flag
    # @param flag_key [String, Symbol] The flag key
    # @param context [Hash] The evaluation context
    # @param default_value [Boolean] Default value if flag not found
    # @return [Boolean]
    def evaluate_boolean(flag_key, context = {}, default_value = false)
      # Normalize key to symbol for lookup (flags are stored with symbol keys)
      flag = @flags[flag_key.to_sym]

      # Flag doesn't exist
      return default_value unless flag

      # Flag is not a boolean type
      unless flag[:type] == 'boolean'
        warn "[ToggleCraft] Flag #{flag_key} is not a boolean flag"
        return default_value
      end

      # Flag is disabled
      return false unless flag[:enabled]

      # Evaluate targeting rules
      if flag[:rules]&.any?
        flag[:rules].each do |rule|
          if evaluate_rule(rule, context)
            return rule[:value].nil? ? flag[:value] : rule[:value]
          end
        end
      end

      # Return default flag value
      flag[:value].nil? ? default_value : flag[:value]
    end

    # Evaluate a multivariate flag
    # @param flag_key [String] The flag key
    # @param context [Hash] The evaluation context
    # @param default_variant [String, nil] Default variant if flag not found
    # @return [String, nil]
    def evaluate_multivariate(flag_key, context = {}, default_variant = nil)
      # Normalize key to symbol for lookup (flags are stored with symbol keys)
      flag = @flags[flag_key.to_sym]

      # Flag doesn't exist
      return default_variant unless flag

      # Flag is not a multivariate type
      unless flag[:type] == 'multivariate'
        warn "[ToggleCraft] Flag #{flag_key} is not a multivariate flag"
        return default_variant
      end

      # Flag is disabled
      return default_variant unless flag[:enabled]

      # Evaluate targeting rules
      if flag[:rules]&.any?
        flag[:rules].each do |rule|
          return rule[:variant] || flag[:default_variant] || default_variant if evaluate_rule(rule, context)
        end
      end

      # Use weighted distribution if weights are defined
      if flag[:weights]&.any?
        variant = select_variant_by_weight(flag_key, flag[:weights], context)
        return variant if variant
      end

      # Return default variant
      flag[:default_variant] || default_variant
    end

    # Evaluate a percentage rollout flag
    # @param flag_key [String, Symbol] The flag key
    # @param context [Hash] The evaluation context
    # @param default_value [Boolean] Default value if flag not found
    # @return [Boolean]
    def evaluate_percentage(flag_key, context = {}, default_value = false)
      # Normalize key to symbol for lookup (flags are stored with symbol keys)
      flag = @flags[flag_key.to_sym]

      # Flag doesn't exist
      return default_value unless flag

      # Flag is not a percentage type
      unless flag[:type] == 'percentage'
        warn "[ToggleCraft] Flag #{flag_key} is not a percentage flag"
        return default_value
      end

      # Flag is disabled
      return false unless flag[:enabled]

      # Evaluate targeting rules first
      if flag[:rules]&.any?
        flag[:rules].each do |rule|
          return rule[:enabled].nil? || rule[:enabled] if evaluate_rule(rule, context)
        end
      end

      # Get current percentage (considering rollout stages)
      percentage = current_percentage_for_flag(flag)

      # Check percentage boundaries
      return false if percentage <= 0
      return true if percentage >= 100

      # Use consistent hashing based on user ID or random value
      user_id = context.dig(:user, :id) || context.dig(:user, :email) || SecureRandom.uuid
      hash_value = Utils.hash_key("#{flag_key}:#{user_id}")

      hash_value < percentage
    end

    # Calculate the current percentage for a flag based on rollout stages
    # @param flag [Hash] The percentage flag object
    # @return [Integer] The current percentage to use
    def current_percentage_for_flag(flag)
      # If no rollout stages, use base percentage
      return flag[:percentage] if flag[:rollout_stages].nil? || flag[:rollout_stages].empty?

      now = Time.now
      active_stage = nil
      latest_start_time = nil

      # Find the most recent active stage
      flag[:rollout_stages].each do |stage|
        start_at = Time.parse(stage[:start_at])
        end_at = stage[:end_at] ? Time.parse(stage[:end_at]) : nil

        # Check if stage is currently active
        is_active = start_at <= now && (end_at.nil? || end_at > now)

        if is_active && (latest_start_time.nil? || start_at > latest_start_time)
          active_stage = stage
          latest_start_time = start_at
        end
      end

      # Return active stage percentage, or fall back to base percentage
      active_stage ? active_stage[:percentage] : flag[:percentage]
    end

    # Get the current percentage value of a flag
    # @param flag_key [String, Symbol] The flag key
    # @return [Integer, nil]
    def percentage(flag_key)
      # Normalize key to symbol for lookup (flags are stored with symbol keys)
      flag = @flags[flag_key.to_sym]

      return nil unless flag && flag[:type] == 'percentage'

      current_percentage_for_flag(flag)
    end

    # Evaluate a single rule
    # @param rule [Hash] The rule to evaluate
    # @param context [Hash] The evaluation context
    # @return [Boolean]
    def evaluate_rule(rule, context)
      return false if rule[:conditions].nil? || rule[:conditions].empty?

      result = nil
      previous_combinator = nil

      rule[:conditions].each do |condition|
        condition_result = evaluate_condition(condition, context)

        result = if result.nil?
                   condition_result
                 else
                   # Apply combinator logic
                   case previous_combinator
                   when 'OR'
                     result || condition_result
                   else
                     # Default to AND
                     result && condition_result
                   end
                 end

        previous_combinator = condition[:combinator] || 'AND'

        # Early exit for AND conditions
        return false if !result && previous_combinator == 'AND'

        # Early exit for OR conditions
        return true if result && previous_combinator == 'OR'
      end

      result || false
    end

    # Evaluate a single condition
    # @param condition [Hash] The condition to evaluate
    # @param context [Hash] The evaluation context
    # @return [Boolean]
    def evaluate_condition(condition, context)
      attribute_value = Utils.get_nested_property(context, condition[:attribute])
      Utils.evaluate_operator(attribute_value, condition[:operator], condition[:values] || [])
    end

    # Select a variant based on weights using consistent hashing
    # @param flag_key [String] The flag key
    # @param weights [Hash] Variant weights
    # @param context [Hash] The evaluation context
    # @return [String, nil]
    def select_variant_by_weight(flag_key, weights, context)
      # Calculate total weight
      total_weight = 0
      variants = []

      weights.each do |variant, weight|
        total_weight += weight
        variants << { variant: variant.to_s, weight: weight }
      end

      return nil if total_weight.zero?

      # Use consistent hashing
      user_id = context.dig(:user, :id) || context.dig(:user, :email) || SecureRandom.uuid
      hash = Utils.hash_key("#{flag_key}:#{user_id}")
      scaled_hash = (hash.to_f / 100) * total_weight

      # Select variant based on hash
      accumulator = 0
      variants.each do |v|
        accumulator += v[:weight]
        return v[:variant] if scaled_hash < accumulator
      end

      # Fallback to last variant
      variants.last&.dig(:variant)
    end

    # Check if a flag exists
    # @param flag_key [String] The flag key
    # @return [Boolean]
    def has_flag?(flag_key)
      # Normalize key to symbol for lookup (flags are stored with symbol keys)
      @flags.key?(flag_key.to_sym)
    end

    # Get all flag keys
    # @return [Array<String>]
    def flag_keys
      @flags.keys
    end

    # Get flag metadata
    # @param flag_key [String, Symbol] The flag key
    # @return [Hash, nil]
    def flag_metadata(flag_key)
      # Normalize key to symbol for lookup (flags are stored with symbol keys)
      flag = @flags[flag_key.to_sym]
      return nil unless flag

      metadata = {
        type: flag[:type],
        enabled: flag[:enabled]
      }

      case flag[:type]
      when 'multivariate'
        metadata[:variants] = flag[:variants]
        metadata[:default_variant] = flag[:default_variant]
      when 'percentage'
        metadata[:percentage] = flag[:percentage]
      end

      metadata
    end

    # Evaluate any flag type
    # @param flag_key [String, Symbol] The flag key
    # @param context [Hash] The evaluation context
    # @param default_value [Object] Default value
    # @return [Object]
    def evaluate(flag_key, context = {}, default_value = false)
      # Normalize key to symbol for lookup (flags are stored with symbol keys)
      flag = @flags[flag_key.to_sym]
      return default_value unless flag

      case flag[:type]
      when 'boolean'
        evaluate_boolean(flag_key, context, default_value)
      when 'multivariate'
        evaluate_multivariate(flag_key, context, default_value)
      when 'percentage'
        evaluate_percentage(flag_key, context, default_value)
      else
        warn "[ToggleCraft] Unknown flag type: #{flag[:type]}"
        default_value
      end
    end
  end
end
