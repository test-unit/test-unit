# Author:: Nathaniel Talbott.
# Copyright:: Copyright (c) 2000-2002 Nathaniel Talbott. All rights reserved.
# License:: Ruby license.

require 'test/unit'

module Test
  module Unit
    class TC_Error < TestCase
      TF_Exception = Struct.new('TF_Exception', :message, :backtrace)
      def test_display
        ex = TF_Exception.new("message1\nmessage2", ['line1', 'line2'])
        e = Error.new("name", ex)
        assert_equal("name: #{TF_Exception.name}: message1", e.short_display)
        assert_equal(<<EOM.strip, e.long_display)
Error:
name:
Struct::TF_Exception: message1
message2
    line1
    line2
EOM
      end

      class TestRactorPortSend < self
        def setup
          unless Unit.ractor_available?
            omit("Ractor::Port in Ruby 4.1 or later is required")
          end
          @port = Ractor::Port.new
          exception = NoMethodError.new("undefined method 'put'",
                                        :put,
                                        receiver: $stderr)
          exception.set_backtrace(["line1", "line2"])
          @error = Error.new("name", exception)
        end

        def test_not_truncated
          assert_raise(Ractor::Error) do
            @port.send(@error)
          end
        end

        def test_truncated
          @port.send(@error.truncate_for_sending)
          error = @port.receive
          assert_equal({
                         message: "NoMethodError: undefined method 'put'",
                         location: ["line1", "line2"],
                         exception: nil,
                       },
                       {
                         message: error.message,
                         location: error.location,
                         exception: error.exception,
                       })
        end
      end
    end
  end
end
