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
    end
  end
end
