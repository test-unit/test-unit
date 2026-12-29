# Author:: Nathaniel Talbott.
# Copyright:: Copyright (c) 2000-2002 Nathaniel Talbott. All rights reserved.
# License:: Ruby license.

require 'test/unit/testcase'
require 'test/unit/testresult'

module Test
  module Unit
    class TC_TestResult < TestCase
      def setup
        @my_result = TestResult.new
        @my_result.add_assertion()
        @failure = "failure"
        @my_result.add_failure(@failure)
        @error = "error"
        @my_result.add_error(@error)
      end

      def test_result_changed_notification
        called1 = false
        @my_result.add_listener(TestResult::CHANGED) do |result|
          assert_equal(@my_result, result)
          called1 = true
        end
        @my_result.add_assertion
        assert_true(called1)

        called1, called2 = false, false
        @my_result.add_listener(TestResult::CHANGED) do |result|
          assert_equal(@my_result, result)
          called2 = true
        end
        @my_result.add_assertion
        assert_equal([true, true], [called1, called2])

        called1, called2 = false, false
        @my_result.add_failure("")
        assert_equal([true, true], [called1, called2])

        called1, called2 = false, false
        @my_result.add_error("")
        assert_equal([true, true], [called1, called2])

        called1, called2 = false, false
        @my_result.add_run
        assert_equal([true, true], [called1, called2])
      end

      def test_fault_notification
        called1 = false
        fault = "fault"
        @my_result.add_listener(TestResult::FAULT) do |passed_fault|
          assert_equal(fault, passed_fault)
          called1 = true
        end

        @my_result.add_assertion
        assert_false(called1)

        @my_result.add_failure(fault)
        assert_true(called1)

        called1, called2 = false, false
        @my_result.add_listener(TestResult::FAULT) do |passed_fault|
          assert_equal(fault, passed_fault)
          called2 = true
        end

        @my_result.add_assertion
        assert_equal([false, false], [called1, called2])

        called1, called2 = false, false
        @my_result.add_failure(fault)
        assert_equal([true, true], [called1, called2])

        called1, called2 = false, false
        @my_result.add_error(fault)
        assert_equal([true, true], [called1, called2])

        called1, called2 = false, false
        @my_result.add_run
        assert_equal([false, false], [called1, called2])
      end

      def test_passed?
        result = TestResult.new
        assert_true(result.passed?)

        result.add_assertion
        assert_true(result.passed?)

        result.add_run
        assert_true(result.passed?)

        result.add_failure("")
        assert_false(result.passed?)

        result = TestResult.new
        result.add_error("")
        assert_false(result.passed?)
      end

      def test_faults
        assert_equal([@failure, @error], @my_result.faults)

        notification = "notification"
        @my_result.add_notification(notification)
        assert_equal([@failure, @error, notification], @my_result.faults)
      end

      def test_threads
        result = TestResult.new
        n_threads = 4
        n_tests = 5000
        threads = n_threads.times.collect do
          Thread.new do
            n_tests.times do
              result.add_run
              result.add_pass
              result.add_assertion
              result.add_failure("failure")
              result.add_error("error")
              result.add_pending("pending")
              result.add_omission("omission")
              result.add_notification("notification")
            end
          end
        end
        threads.each(&:join)
        n = n_threads * n_tests
        assert_equal([n] * 8 + [n * 5],
                     [
                       result.run_count,
                       result.pass_count,
                       result.assertion_count,
                       result.failure_count,
                       result.error_count,
                       result.pending_count,
                       result.omission_count,
                       result.notification_count,
                       result.faults.size,
                     ])
      end

      def test_add_in_listener
        result = TestResult.new
        result.add_listener(TestResult::FAULT) do
          # This is in another thread because this must not wait for the
          # thread that calls this listener.
          Thread.new {result.add_assertion}.join
        end
        result.add_error("error")
        assert_equal([1, 1], [result.error_count, result.assertion_count])
      end
    end

    class TestTestResultSignalHandler < TestCase
      class << self
        # We can't set a signal handler in non-main Ractor.
        def parallel_safe?
          false
        end
      end

      def test_add_assertion
        omit("Windows doesn't support SIGUSR2") if Gem.win_platform?
        result = TestResult.new
        called = false
        default_handler = trap(:USR2) do
          result.add_assertion
          called = true
        end
        begin
          Process.kill(:USR2, Process.pid)
          100.times do
            break if called
            sleep(0.01)
          end
        ensure
          trap(:USR2, default_handler || "DEFAULT")
        end
        assert_equal([true, 1], [called, result.assertion_count])
      end
    end
  end
end
