#--
#
# Author:: Nathaniel Talbott.
# Copyright:: Copyright (c) 2000-2003 Nathaniel Talbott. All rights reserved.
# Copyright:: Copyright (c) 2008-2011 Kouhei Sutou. All rights reserved.
# License:: Ruby license.

require_relative 'error'
require_relative 'test-suite-runner'

module Test
  module Unit

    # A collection of tests which can be #run.
    #
    # Note: It is easy to confuse a TestSuite instance with
    # something that has a static suite method; I know because _I_
    # have trouble keeping them straight. Think of something that
    # has a suite method as simply providing a way to get a
    # meaningful TestSuite instance.
    class TestSuite
      class << self
        def test_suite?
          true
        end

        def test_case?
          false
        end
      end

      attr_reader :name, :tests, :test_case, :start_time, :elapsed_time

      # Test suite that has higher priority is ran prior to
      # test suites that have lower priority.
      attr_accessor :priority

      STARTED = (name + "::STARTED").freeze
      STARTED_OBJECT = (name + "::STARTED::OBJECT").freeze
      FINISHED = (name + "::FINISHED").freeze
      FINISHED_OBJECT = (name + "::FINISHED::OBJECT").freeze

      # Creates a new TestSuite with the given name.
      def initialize(name="Unnamed TestSuite", test_case=nil)
        @name = name
        @tests = []
        @test_case = test_case
        @priority = 0
        @start_time = nil
        @elapsed_time = nil
      end

      # Returns the ID that a worker uses to find the same test suite.
      # The name isn't enough because test cases can have the same name.
      def id # :nodoc:
        [constant_name(@test_case), @name]
      end

      # Yields each test with the ID that a worker uses to find the same
      # test. Tests in a test case have the same name when they use the
      # same data label. So the ID has the ordinal number in them.
      def each_test_with_id # :nodoc:
        @tests.each do |test|
          if test.class.test_suite?
            yield(test, test.id)
          else
            yield(test, [constant_name(test.class), test.name, test.same_name_ordinal])
          end
        end
      end

      def test_ids # :nodoc:
        ids = []
        each_test_with_id do |test, id|
          if test.class.test_suite?
            ids << [id, test.test_ids]
          else
            ids << [id]
          end
        end
        ids
      end

      def parallel_safe?
        return true if @test_case.nil?
        @test_case.parallel_safe?
      end

      def parallel_safe_recursive?
        return false unless parallel_safe?
        sub_test_suites = @tests.select {|test| test.class.test_suite?}
        sub_test_suites.all? {|test_suite| test_suite.parallel_safe_recursive?}
      end

      def have_fixture?
        return false if @test_case.nil?
        return true if @test_case.method(:startup).owner != TestCase.singleton_class
        return true if @test_case.method(:shutdown).owner != TestCase.singleton_class
        false
      end

      # Runs the tests and/or suites contained in this
      # TestSuite.
      def run(worker_context, &progress_block)
        run_context = worker_context.run_context
        if run_context
          runner_class = run_context.runner_class
        else
          runner_class = TestSuiteRunner
        end
        runner_class.new(self).run(worker_context) do |event, *args|
          case event
          when STARTED
            @start_time = Time.now
          when FINISHED
            @elapsed_time = Time.now - @start_time
          end
          yield(event, *args)
        end
      end

      # Adds the test to the suite.
      def <<(test)
        @tests << test
        self
      end

      def delete(test)
        @tests.delete(test)
      end

      def delete_tests(tests)
        @tests -= tests
      end

      # Returns the rolled up number of tests in this suite;
      # i.e. if the suite contains other suites, it counts the
      # tests within those suites, not the suites themselves.
      def size
        total_size = 0
        @tests.each { |test| total_size += test.size }
        total_size
      end

      def empty?
        size.zero?
      end

      # Overridden to return the name given the suite at
      # creation.
      def to_s
        @name
      end

      # It's handy to be able to compare TestSuite instances.
      def ==(other)
        return false unless(other.kind_of?(self.class))
        return false unless(@name == other.name)
        @tests == other.tests
      end

      def passed?
        @tests.all?(&:passed?)
      end

      private
      # Returns the original name because a test case can override .name.
      def constant_name(test_case)
        return nil if test_case.nil?
        name = Module.instance_method(:name).bind(test_case).call
        # The name of a class in an anonymous class has the address. It's
        # different in each worker process.
        return nil if name.nil? or name.start_with?("#<")
        name
      end
    end
  end
end
