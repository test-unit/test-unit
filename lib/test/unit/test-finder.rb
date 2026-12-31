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
        @tests_without_constant_name = {}
        add_suite(test_suite)
      end

      def find(id, test_ids=nil)
        if test_ids
          create_test_suite(id, test_ids)
        else
          find_by_id(id)
        end
      end

      private
      def find_by_id(id)
        # The constant name in this process may be different from the
        # one in the main process. For example, a method that is shared
        # by test files defines sub test cases that have the same name
        # and the test files are loaded in a different order.
        @tests[id] || @tests_without_constant_name[id.drop(1)]
      end

      def create_test_suite(id, test_ids)
        base_test_suite = find_by_id(id)
        test_suite = TestSuite.new(base_test_suite.name,
                                   base_test_suite.test_case)
        test_ids.each do |test_id, sub_test_ids|
          test_suite << find(test_id, sub_test_ids)
        end
        test_suite
      end

      def add_suite(test_suite)
        add_test(test_suite.id, test_suite)
        test_suite.each_test_with_id do |test, id|
          if test.class.test_suite?
            add_suite(test)
          else
            add_test(id, test)
          end
        end
      end

      def add_test(id, test)
        @tests[id] ||= test
        @tests_without_constant_name[id.drop(1)] ||= test
      end
    end
  end
end
