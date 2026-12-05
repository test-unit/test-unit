#--
#
# Author:: Tsutomu Katsube.
# Copyright:: Copyright (c) 2026 Tsutomu Katsube. All rights reserved.
# License:: Ruby license.

module Test
  module Unit
    class TestFinder # :nodoc:
      def initialize(test_suite)
        @tests = {}
        add_suite(test_suite)
      end

      def find(name, test_names=nil)
        if test_names
          create_test_suite(name, test_names)
        else
          @tests[name]
        end
      end

      private
      def create_test_suite(name, test_names)
        test_suite = TestSuite.new(name, @tests[name].test_case)
        test_names.each do |test_name, sub_test_names|
          test_suite << find(test_name, sub_test_names)
        end
        test_suite
      end

      def add_suite(test_suite)
        @tests[test_suite.name] ||= test_suite
        test_suite.tests.each do |test|
          if test.class.test_suite?
            add_suite(test)
          else
            @tests[test.name] ||= test
          end
        end
      end
    end
  end
end
