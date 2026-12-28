#--
#
# Author:: Tsutomu Katsube.
# Copyright:: Copyright (c) 2025 Tsutomu Katsube. All rights reserved.
# License:: Ruby license.

require "optparse"
require "socket"

parser = OptionParser.new
load_paths = []
parser.on("--load-path=PATH") do |path|
  load_paths << path
end
base_directory = nil
parser.on("--base-directory=PATH") do |path|
  base_directory = path
end
worker_id = nil
parser.on("--worker-id=ID", Integer) do |id|
  worker_id = id
end
remote_ip_address = nil
parser.on("--ip-address=ADDRESS") do |address|
  remote_ip_address = address
end
remote_ip_port = nil
parser.on("--ip-port=PORT", Integer) do |port|
  remote_ip_port = port
end
notify_no_assertions = false
parser.on("--notify-no-assertions") do
  notify_no_assertions = true
end
test_paths = parser.parse!
$LOAD_PATH.unshift(*load_paths)

require_relative "../unit"
Test::Unit::TestCase.notify_no_assertions = true if notify_no_assertions
require_relative "collector/load"
require_relative "process-test-result"
require_relative "test-finder"
require_relative "worker-context"
Test::Unit::AutoRunner.need_auto_run = false
collector = Test::Unit::Collector::Load.new
collector.base = base_directory
suite = collector.collect(*test_paths)
test_finder = Test::Unit::TestFinder.new(suite)

io_open = lambda do |&block|
  if Gem.win_platform?
    TCPSocket.open(remote_ip_address, remote_ip_port) do |data_socket|
      Marshal.dump(Process.pid, data_socket)
      data_socket.flush
      block.call(data_socket, data_socket)
    end
  else
    IO.open(Test::Unit::TestSuiteProcessRunner::MAIN_TO_WORKER_INPUT_FILENO) do |data_input|
      IO.open(Test::Unit::TestSuiteProcessRunner::WORKER_TO_MAIN_OUTPUT_FILENO) do |data_output|
        block.call(data_input, data_output)
      end
    end
  end
end

io_open.call do |data_input, data_output|
  loop do
    Marshal.dump({status: :ready}, data_output)
    data_output.flush
    test_name, test_names = Marshal.load(data_input)
    break if test_name.nil?
    test = test_finder.find(test_name, test_names)
    result = Test::Unit::ProcessTestResult.new(data_output)
    run_context = Test::Unit::TestRunContext.new(Test::Unit::TestSuiteRunner)

    event_listener = lambda do |event_name, *args|
      data_output.write(Marshal.dump({status: :event, event_name: event_name, args: args}))
      data_output.flush
    end
    if test.class.test_suite?
      test_suite = test
    else
      test_suite = Test::Unit::TestSuite.new(test.class.name, test.class)
      test_suite << test
    end
    runner = Test::Unit::TestSuiteRunner.new(test_suite)
    worker_context = Test::Unit::WorkerContext.new(worker_id, run_context, result)
    runner.run(worker_context, &event_listener)
  end
  Marshal.dump({status: :done}, data_output)
  data_output.flush

  Marshal.load(data_input)
end
