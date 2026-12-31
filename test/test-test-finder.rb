require "test/unit"

module Test
  module Unit
    class TestTestFinder < TestCase
      class TestStandalone < self
        def setup
          @test_case = Class.new(TestCase) do
            def self.name
              "test-case"
            end

            def test_in_test_case
            end
          end
          @test_finder = TestFinder.new(@test_case.suite)
        end

        def test_find_test
          assert_equal(@test_case.new("test_in_test_case"),
                       @test_finder.find([nil, "test_in_test_case(test-case)", 1]))
        end

        def test_find_test_different_constant_name
          assert_equal(@test_case.new("test_in_test_case"),
                       @test_finder.find(["TEST_X", "test_in_test_case(test-case)", 1]))
        end

        def test_find_test_suite
          assert_equal(@test_case.suite,
                       @test_finder.find([nil, "test-case"]))
        end

        def test_not_found
          assert_nil(@test_finder.find([nil, "test_nonexistent(test-case)", 1]))
        end
      end

      class TestSubTestCase < self
        def setup
          @test_case = Class.new(TestCase) do
            def self.name
              "test-case"
            end
          end
          @sub_test_case = @test_case.sub_test_case("sub-test-case") do
            def test_in_sub_test_case
            end
          end
          test_suite = @test_case.suite
          test_suite << @sub_test_case.suite
          @test_finder = TestFinder.new(test_suite)
        end

        def test_find_test
          name = "test_in_sub_test_case(test-case::sub-test-case)"
          assert_equal(@sub_test_case.new("test_in_sub_test_case"),
                       @test_finder.find([nil, name, 1]))
        end

        def test_find_test_suite
          assert_equal(@sub_test_case.suite,
                       @test_finder.find([nil, "test-case::sub-test-case"]))
        end
      end

      class TestTestNames < self
        def setup
          @test_case = Class.new(TestCase) do
            def self.name
              "test-case"
            end

            def test_in_test_case1
            end

            def test_in_test_case2
            end
          end
          @sub_test_case = @test_case.sub_test_case("sub-test-case") do
            def test_in_sub_test_case
            end
          end
          test_suite = @test_case.suite
          test_suite << @sub_test_case.suite
          @test_finder = TestFinder.new(test_suite)
        end

        def test_find_test_suite
          test_suite = TestSuite.new("test-case", @test_case)
          test_suite << @test_case.new("test_in_test_case1")
          assert_equal(test_suite,
                       @test_finder.find([nil, "test-case"],
                                         [[[nil, "test_in_test_case1(test-case)", 1]]]))
        end

        def test_find_sub_test_suite
          sub_test_suite = TestSuite.new("test-case::sub-test-case",
                                         @sub_test_case)
          sub_test_suite << @sub_test_case.new("test_in_sub_test_case")
          test_suite = TestSuite.new("test-case", @test_case)
          test_suite << sub_test_suite
          assert_equal(test_suite,
                       @test_finder.find([nil, "test-case"],
                                         [
                                           [
                                             [nil, "test-case::sub-test-case"],
                                             [[[nil, "test_in_sub_test_case(test-case::sub-test-case)", 1]]],
                                           ],
                                         ]))
        end

        def test_find_empty_test_suite
          assert_equal(TestSuite.new("test-case", @test_case),
                       @test_finder.find([nil, "test-case"], []))
        end
      end

      class TestSameNameTestSuites < self
        def setup
          @test_case = Class.new(TestCase) do
            def self.name
              "test-case"
            end

            def test_in_test_case1
            end

            def test_in_test_case2
            end
          end
          test_suite1 = TestSuite.new("test-case", @test_case)
          test_suite1 << @test_case.new("test_in_test_case1")
          test_suite2 = TestSuite.new("test-case", @test_case)
          test_suite2 << @test_case.new("test_in_test_case2")
          root_test_suite = TestSuite.new("root")
          root_test_suite << test_suite1
          root_test_suite << test_suite2
          @test_finder = TestFinder.new(root_test_suite)
        end

        def test_find_test_suite
          test_suite = TestSuite.new("test-case", @test_case)
          test_suite << @test_case.new("test_in_test_case2")
          assert_equal(test_suite,
                       @test_finder.find([nil, "test-case"],
                                         [[[nil, "test_in_test_case2(test-case)", 1]]]))
        end
      end

      class TestSameNameTests < self
        # Finds all tests in the way a worker does.
        def find_tests(test_suite)
          test_finder = TestFinder.new(test_suite)
          tests = []
          test_suite.each_test_with_id do |test, id|
            if test.class.test_suite?
              tests.concat(test_finder.find(id, test.test_ids).tests)
            else
              tests << test_finder.find(id)
            end
          end
          tests
        end

        def create_same_data_label_test_suite
          test_case = Class.new(TestCase) do
            def test_data(data)
            end
          end
          test_suite = TestSuite.new("test-case", test_case)
          [1, 2].each do |data|
            test = test_case.new("test_data")
            test.assign_test_data("label", data)
            test.same_name_ordinal = data
            test_suite << test
          end
          test_suite
        end

        def test_data_label
          test_suite = create_same_data_label_test_suite
          assert_equal([1, 2],
                       find_tests(test_suite).collect(&:data))
        end

        def test_data_label_different_constant_name
          test_suite = create_same_data_label_test_suite
          test_finder = TestFinder.new(test_suite)
          tests = test_suite.tests.collect do |test|
            test_finder.find(["TEST_X", test.name, test.same_name_ordinal])
          end
          assert_equal([1, 2], tests.collect(&:data))
        end

        # They must have constant names. Workers can't distinguish
        # anonymous test cases that have the same name.
        class NamedTestCase1 < TestCase
          class << self
            def name
              "test-case"
            end
          end

          # This doesn't start with "test" not to be collected.
          def nothing
          end
        end

        class NamedTestCase2 < NamedTestCase1
        end

        def test_test_case
          test_suite = TestSuite.new("all")
          test_suite << NamedTestCase1.new("nothing")
          test_suite << NamedTestCase2.new("nothing")
          assert_equal([NamedTestCase1, NamedTestCase2],
                       find_tests(test_suite).collect(&:class))
        end

        def test_test_suite
          test_suite = TestSuite.new("all")
          [NamedTestCase1, NamedTestCase2].each do |test_case|
            sub_test_suite = TestSuite.new(test_case.name, test_case)
            sub_test_suite << test_case.new("nothing")
            test_suite << sub_test_suite
          end
          assert_equal([NamedTestCase1, NamedTestCase2],
                       find_tests(test_suite).collect(&:class))
        end
      end
    end
  end
end
