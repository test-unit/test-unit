#--
#
# Author:: Tsutomu Katsube.
# Copyright:: Copyright (c) 2026 Tsutomu Katsube. All rights reserved.
# License:: Ruby license.

module Test
  module Unit
    class RactorTestResult
      class << self
        def test_result?
          true
        end
      end

      def initialize(port)
        @port = port
      end

      def add_run
        send_result(__method__)
      end

      def add_pass
        send_result(__method__)
      end

      # Records an individual assertion.
      def add_assertion
        send_result(__method__)
      end

      def add_error(error)
        send_result(__method__, error)
      rescue Ractor::Error
        send_result(__method__, error.truncate_for_sending)
      end

      def add_failure(failure)
        send_result(__method__, failure)
      end

      def add_pending(pending)
        send_result(__method__, pending)
      end

      def add_omission(omission)
        send_result(__method__, omission)
      end

      def add_notification(notification)
        send_result(__method__, notification)
      end

      private

      def send_result(action, *args)
        @port.send({status: :result, action: action, args: args})
      end
    end
  end
end
