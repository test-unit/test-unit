#--
#
# Author:: Tsutomu Katsube.
# Copyright:: Copyright (c) 2025 Tsutomu Katsube. All rights reserved.
# License:: Ruby license.

require "socket"

require_relative "process-test-result"
require_relative "sub-test-result"
require_relative "test-process-run-context"
require_relative "test-suite-runner"

module Test
  module Unit
    class TestSuiteProcessRunner < TestSuiteRunner
      MAIN_TO_WORKER_INPUT_FILENO = 3
      WORKER_TO_MAIN_OUTPUT_FILENO = 4

      # This is reported as an error when a worker exits before it
      # finishes its tests.
      class WorkerExitedError < StandardError
      end

      class << self
        class Worker
          attr_reader :pid, :main_to_worker_output, :worker_to_main_input
          # The name of the test or the test suite that is sent to the
          # worker.
          attr_reader :sent_name
          attr_reader :running_test_name
          def initialize(pid, main_to_worker_output, worker_to_main_input)
            @pid = pid
            @main_to_worker_output = main_to_worker_output
            @worker_to_main_input = worker_to_main_input
            @sent_name = nil
            @test_suite_sent = false
            @running_test_name = nil
            @status = nil
          end

          def connect(data_socket)
            @main_to_worker_output = data_socket
            @worker_to_main_input = data_socket
          end

          def receive
            data = Marshal.load(@worker_to_main_input)
            update_names(data)
            data
          rescue EOFError, SystemCallError
            {status: :exited}
          rescue ArgumentError => error
            # The worker exited before it sent all data.
            raise unless error.message == "marshal data too short"
            {status: :exited}
          end

          def send(data)
            Marshal.dump(data, @main_to_worker_output)
            @main_to_worker_output.flush
          rescue SystemCallError
            # The worker exited. #receive returns :exited for it.
          end

          def run_test(test_name)
            # This is [test_suite_name, test_names] for a test case that
            # has the test case level fixture.
            @sent_name, sub_test_names = test_name
            @test_suite_sent = !sub_test_names.nil?
            send(test_name)
          end

          def wait
            return @status if exited?
            begin
              _, @status = Process.waitpid2(@pid)
            ensure
              close
            end
            @status
          end

          def check_exited
            return if exited?
            _, @status = Process.waitpid2(@pid, Process::WNOHANG)
          end

          def test_suite_sent?
            @test_suite_sent
          end

          def exited?
            not @status.nil?
          end

          def close
            [@main_to_worker_output, @worker_to_main_input].each do |io|
              next if io.nil? or io.closed?
              begin
                io.close
              rescue SystemCallError
                # The worker exited before it read all data.
              end
            end
          end

          private
          def update_names(data)
            case data[:status]
            when :ready
              @sent_name = nil
              @test_suite_sent = false
            when :event
              case data[:event_name]
              when TestCase::STARTED
                @running_test_name, = data[:args]
              when TestCase::FINISHED
                @running_test_name = nil
              end
            end
          end
        end

        def run_all_tests(result, options)
          n_workers = TestSuiteRunner.n_workers
          test_suite = options[:test_suite]

          start_tcp_server do |tcp_server|
            workers = []
            begin
              n_workers.times do |i|
                load_paths = options[:load_paths]
                base_directory = options[:base_directory]
                test_paths = options[:test_paths]
                command_line = [Gem.ruby, File.join(__dir__, "process-worker.rb")]
                load_paths.each do |load_path|
                  command_line << "--load-path" << load_path
                end
                unless base_directory.nil?
                  command_line << "--base-directory" << base_directory
                end
                command_line << "--worker-id" << (i + 1).to_s
                if TestCase.notify_no_assertions?
                  command_line << "--notify-no-assertions"
                end
                if Gem.win_platform?
                  local_address = tcp_server.local_address
                  command_line << "--ip-address" << local_address.ip_address
                  command_line << "--ip-port" << local_address.ip_port.to_s
                end
                command_line.concat(test_paths)
                if Gem.win_platform?
                  # On Windows, file descriptors 3 and above cannot be passed to
                  # child processes.
                  pid = spawn(*command_line)
                  # They are connected later.
                  workers << Worker.new(pid, nil, nil)
                else
                  main_to_worker_input, main_to_worker_output = IO.pipe
                  worker_to_main_input, worker_to_main_output = IO.pipe
                  pid = spawn(*command_line, {MAIN_TO_WORKER_INPUT_FILENO => main_to_worker_input,
                                              WORKER_TO_MAIN_OUTPUT_FILENO => worker_to_main_output})
                  main_to_worker_input.close
                  worker_to_main_output.close
                  workers << Worker.new(pid, main_to_worker_output, worker_to_main_input)
                end
              end
              accept_workers(tcp_server, workers) if Gem.win_platform?

              run_context = TestProcessRunContext.new(self)
              yield(run_context)
              run_context.progress_block.call(TestSuite::STARTED, test_suite.name)
              run_context.progress_block.call(TestSuite::STARTED_OBJECT, test_suite)

              exited_workers, running_workers = workers.partition(&:exited?)
              exited_workers.each do |worker|
                add_worker_exited_error(result, test_suite, worker)
              end
              worker_inputs = running_workers.collect(&:worker_to_main_input)
              until run_context.test_names.empty? or worker_inputs.empty? do
                select_each_worker(worker_inputs, workers) do |worker_to_main_input, worker, data|
                  case data[:status]
                  when :ready
                    test_name = run_context.test_names.shift
                    break if test_name.nil?
                    worker.run_test(test_name)
                  when :result
                    add_result(result, data)
                  when :event
                    emit_event(options[:event_listener], data)
                  when :exited
                    worker_inputs.delete(worker_to_main_input)
                    add_worker_exited_error(result, test_suite, worker)
                  end
                end
              end
              unless run_context.test_names.empty?
                add_not_run_error(result, test_suite, run_context.test_names)
              end
              workers.each do |worker|
                next if worker.exited?
                worker.send(nil)
              end
              until worker_inputs.empty? do
                select_each_worker(worker_inputs, workers) do |worker_to_main_input, worker, data|
                  case data[:status]
                  when :result
                    add_result(result, data)
                  when :event
                    emit_event(options[:event_listener], data)
                  when :done
                    worker_inputs.delete(worker_to_main_input)
                    worker.send(nil)
                  when :exited
                    worker_inputs.delete(worker_to_main_input)
                    add_worker_exited_error(result, test_suite, worker)
                  end
                end
              end
            rescue Exception
              # Workers that wait for the next test exit when their input
              # is closed.
              workers.each(&:close)
              raise
            ensure
              workers.each do |worker|
                worker.wait
              end
            end

            run_context.progress_block.call(TestSuite::FINISHED, test_suite.name)
            run_context.progress_block.call(TestSuite::FINISHED_OBJECT, test_suite)
          end
        end

        private
        def start_tcp_server
          if Gem.win_platform?
            TCPServer.open("127.0.0.1", 0) do |tcp_server|
              yield(tcp_server)
            end
          else
            yield
          end
        end

        def accept_workers(tcp_server, workers)
          waiting_workers = workers.dup
          until waiting_workers.empty? do
            if IO.select([tcp_server], nil, nil, 0.1)
              data_socket = tcp_server.accept
              pid = Marshal.load(data_socket)
              worker = waiting_workers.find {|w| w.pid == pid}
              worker.connect(data_socket)
              waiting_workers.delete(worker)
            else
              # A worker may exit before it connects. For example, a test
              # file may call `exit`.
              waiting_workers.each(&:check_exited)
              waiting_workers.reject!(&:exited?)
            end
          end
        end

        def select_each_worker(worker_inputs, workers)
          readables, = IO.select(worker_inputs)
          readables.each do |worker_to_main_input|
            worker = workers.find do |w|
              w.worker_to_main_input == worker_to_main_input
            end
            data = worker.receive
            yield(worker_to_main_input, worker, data)
          end
        end

        def add_result(result, data)
          action = data[:action]
          args = data[:args]
          result.__send__(action, *args)
        end

        def add_worker_exited_error(result, test_suite, worker)
          # The worker may still be running when Marshal.load raises an
          # exception in #marshal_load of an object in a test.
          worker.close
          message = "A worker process exited: #{worker.wait}"
          test_name = worker.running_test_name
          sent_name = worker.sent_name
          if worker.test_suite_sent?
            message += ": Other tests in #{sent_name} may not be run"
          end
          add_error(result, test_name || sent_name || test_suite.name, message)
          result.add_run if test_name
        end

        def add_not_run_error(result, test_suite, test_names)
          names = test_names.collect {|name,| name}
          add_error(result,
                    test_suite.name,
                    "All worker processes exited before they run: " +
                    names.join(", "))
        end

        def add_error(result, name, message)
          exception = WorkerExitedError.new(message)
          exception.set_backtrace([])
          result.add_error(Error.new(name, exception))
        end

        def emit_event(event_listener, data)
          event_name = data[:event_name]
          args = data[:args]
          event_listener.call(event_name, *args)
        end
      end

      def run(worker_context, &progress_block)
        worker_context.run_context.progress_block = progress_block
        run_tests_recursive(@test_suite, worker_context, &progress_block)
      end

      private
      def run_tests_recursive(test_suite, worker_context, &progress_block)
        run_context = worker_context.run_context
        if test_suite.have_fixture?
          run_context.test_names << [test_suite.name, test_suite.test_names]
        else
          test_suite.tests.each do |test|
            if test.class.test_suite?
              run_tests_recursive(test, worker_context, &progress_block)
            else
              run_context.test_names << test.name
            end
          end
        end
      end
    end
  end
end
