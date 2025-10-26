# frozen_string_literal: true

require "concurrent"
require "http"
require "cgi"
require "timeout"

require_relative "togglecraft/version"
require_relative "togglecraft/utils"
require_relative "togglecraft/cache"
require_relative "togglecraft/evaluator"
require_relative "togglecraft/sse_connection"
require_relative "togglecraft/shared_sse_connection"
require_relative "togglecraft/connection_pool"
require_relative "togglecraft/client"

module ToggleCraft
  class Error < StandardError; end
end
