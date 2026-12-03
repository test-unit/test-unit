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

      def find(name)
        @tests[name]
      end

      private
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
