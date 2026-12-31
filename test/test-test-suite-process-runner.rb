require "test/unit"

require "stringio"
require "tmpdir"

module Test
  module Unit
    class TestTestSuiteProcessRunner < TestCase
      class << self
        # This runs processes. It isn't available in non-main Ractor.
        def parallel_safe?
          false
        end
      end

      TIMEOUT_SECONDS = 60

      private
      # Runs the given test script with 2 workers in another process
      # because the process runner loads test files in workers.
      def run_test_script(script)
        base_dir = File.expand_path("..", __dir__)
        Dir.mktmpdir do |dir|
          test_path = File.join(dir, "test-script.rb")
          output_path = File.join(dir, "output.txt")
          File.write(test_path, script)
          pid = spawn(Gem.ruby,
                      "-I", File.join(base_dir, "lib"),
                      File.join(base_dir, "bin", "test-unit"),
                      "--parallel=process",
                      "--n-workers=2",
                      "--no-use-color",
                      test_path,
                      [:out, :err] => [output_path, "w"])
          status = wait_process(pid)
          if status.nil?
            Process.kill(:KILL, pid)
            Process.waitpid(pid)
            flunk("The test run didn't finish:\n#{File.read(output_path)}")
          end
          [status.success?, File.read(output_path)]
        end
      end

      # Timeout isn't used because it leaves a thread. With Ruby 4.0 on
      # Windows, Ractor#value in other tests may not return when there is
      # another thread.
      def wait_process(pid)
        (TIMEOUT_SECONDS * 10).times do
          _, status = Process.waitpid2(pid, Process::WNOHANG)
          return status if status
          sleep(0.1)
        end
        nil
      end

      def extract_results(output)
        errors = output.scan(/^Error: .+$/).collect do |error|
          error.gsub(/pid \d+/, "pid PID")
        end
        [errors.sort, output[/^\d+ tests, .+ errors/]]
      end

      class TestWorker < self
        def setup
          @worker_class = TestSuiteProcessRunner.singleton_class.const_get(:Worker)
        end

        def receive(data)
          @worker_class.new(nil, nil, StringIO.new(data)).receive
        end

        def test_receive
          data = {:status => :ready}
          assert_equal(data, receive(Marshal.dump(data)))
        end

        def test_receive_no_data
          assert_equal({:status => :exited}, receive(String.new))
        end

        def test_receive_incomplete_data
          data = {:status => :result, :args => ["x" * 100]}
          assert_equal({:status => :exited}, receive(Marshal.dump(data)[0..-10]))
        end
      end

      class TestWorkerExited < self
        # On Windows, data that the main process hasn't read yet may be
        # lost when a worker exits by exit!. So we need to wait for the
        # main process.
        def exit_immediately(status)
          if Gem.win_platform?
            "sleep(1); exit!(#{status})"
          else
            "exit!(#{status})"
          end
        end

        def test_exit_in_test
          success, output = run_test_script(<<-SCRIPT)
class TestExit < Test::Unit::TestCase
  def test_1
    #{exit_immediately(29)}
  end

  def test_2
    assert_true(true)
  end

  def test_3
    assert_true(true)
  end
end
          SCRIPT
          assert_equal([
                         false,
                         [
                           [
                             "Error: test_1(TestExit): " +
                             "#{TestSuiteProcessRunner::WorkerExitedError}: " +
                             "A worker process exited: pid PID exit 29",
                           ],
                           "3 tests, 2 assertions, 0 failures, 1 errors",
                         ],
                       ],
                       [success, extract_results(output)])
        end

        def test_exit_in_test_case_with_fixture
          success, output = run_test_script(<<-SCRIPT)
class TestExit < Test::Unit::TestCase
  class << self
    def startup
    end
  end

  def test_1
    assert_true(true)
  end

  def test_2
    #{exit_immediately(29)}
  end

  def test_3
    assert_true(true)
  end
end
          SCRIPT
          assert_equal([
                         false,
                         [
                           [
                             "Error: test_2(TestExit): " +
                             "#{TestSuiteProcessRunner::WorkerExitedError}: " +
                             "A worker process exited: pid PID exit 29: " +
                             "Other tests in TestExit may not be run",
                           ],
                           "2 tests, 1 assertions, 0 failures, 1 errors",
                         ],
                       ],
                       [success, extract_results(output)])
        end

        def test_exit_in_startup
          success, output = run_test_script(<<-SCRIPT)
class TestExit < Test::Unit::TestCase
  class << self
    def startup
      exit!(29)
    end
  end

  def test_1
  end
end
          SCRIPT
          assert_equal([
                         false,
                         [
                           [
                             "Error: TestExit: " +
                             "#{TestSuiteProcessRunner::WorkerExitedError}: " +
                             "A worker process exited: pid PID exit 29: " +
                             "Other tests in TestExit may not be run",
                           ],
                           "0 tests, 0 assertions, 0 failures, 1 errors",
                         ],
                       ],
                       [success, extract_results(output)])
        end

        def test_all_workers_exited
          success, output = run_test_script(<<-SCRIPT)
exit!(29) if File.basename($0) == "process-worker.rb"

class TestExit < Test::Unit::TestCase
  def test_1
  end

  def test_2
  end
end
          SCRIPT
          worker_exited_error =
            "Error: TestExit: " +
            "#{TestSuiteProcessRunner::WorkerExitedError}: " +
            "A worker process exited: pid PID exit 29"
          assert_equal([
                         false,
                         [
                           [
                             worker_exited_error,
                             worker_exited_error,
                             "Error: TestExit: " +
                             "#{TestSuiteProcessRunner::WorkerExitedError}: " +
                             "All worker processes exited before they run: " +
                             "test_1(TestExit), test_2(TestExit)",
                           ],
                           "0 tests, 0 assertions, 0 failures, 3 errors",
                         ],
                       ],
                       [success, extract_results(output)])
        end
      end
    end
  end
end
