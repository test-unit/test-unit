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
                       @test_finder.find("test_in_test_case(test-case)"))
        end

        def test_find_test_suite
          assert_equal(@test_case.suite,
                       @test_finder.find("test-case"))
        end

        def test_not_found
          assert_nil(@test_finder.find("test_nonexistent(test-case)"))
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
                       @test_finder.find(name))
        end

        def test_find_test_suite
          assert_equal(@sub_test_case.suite,
                       @test_finder.find("test-case::sub-test-case"))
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
                       @test_finder.find("test-case",
                                         ["test_in_test_case1(test-case)"]))
        end

        def test_find_sub_test_suite
          sub_test_suite = TestSuite.new("test-case::sub-test-case",
                                         @sub_test_case)
          sub_test_suite << @sub_test_case.new("test_in_sub_test_case")
          test_suite = TestSuite.new("test-case", @test_case)
          test_suite << sub_test_suite
          assert_equal(test_suite,
                       @test_finder.find("test-case",
                                         [
                                           [
                                             "test-case::sub-test-case",
                                             ["test_in_sub_test_case(test-case::sub-test-case)"],
                                           ],
                                         ]))
        end

        def test_find_empty_test_suite
          assert_equal(TestSuite.new("test-case", @test_case),
                       @test_finder.find("test-case", []))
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
                       @test_finder.find("test-case",
                                         ["test_in_test_case2(test-case)"]))
        end
      end
    end
  end
end
