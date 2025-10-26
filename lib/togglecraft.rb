# frozen_string_literal: true

require "concurrent"
require "http"

require_relative "togglecraft/version"
require_relative "togglecraft/utils"
require_relative "togglecraft/cache"
require_relative "togglecraft/evaluator"

module ToggleCraft
  class Error < StandardError; end
end
