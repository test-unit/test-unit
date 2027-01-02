require "test/unit"

require "tmpdir"

module Test
  module Unit
    class TestSameNameTests < TestCase
      class << self
        # This runs processes. It isn't available in non-main Ractor.
        def parallel_safe?
          false
        end
      end

      # Runs the given test script in another process because the process
      # runner loads test files in workers.
      def run_test_script(script)
        base_dir = File.expand_path("..", __dir__)
        Dir.mktmpdir do |dir|
          test_path = File.join(dir, "test-script.rb")
          File.write(test_path, script)
          output = IO.popen([Gem.ruby,
                             "-I", File.join(base_dir, "lib"),
                             File.join(base_dir, "bin", "test-unit"),
                             "--parallel=process",
                             "--n-workers=2",
                             "--no-use-color",
                             test_path,
                             :err => [:child, :out]],
                            &:read)
          [output.scan(/^Failure: .+$/).sort, output[/^\d+ tests, .+ errors/]]
        end
      end

      def test_data_label
        assert_equal([
                       ["Failure: test_data[same](TestData)"],
                       "2 tests, 2 assertions, 1 failures, 0 errors",
                     ],
                     run_test_script(<<-SCRIPT))
class TestData < Test::Unit::TestCase
  data("same", 1)
  data("same", 2)
  def test_data(value)
    assert_equal(1, value)
  end
end
        SCRIPT
      end

      def test_test_case_name
        assert_equal([
                       ["Failure: test_value(same)"],
                       "2 tests, 2 assertions, 1 failures, 0 errors",
                     ],
                     run_test_script(<<-SCRIPT))
class Test1 < Test::Unit::TestCase
  def self.name
    "same"
  end

  def test_value
    assert_equal(1, 1)
  end
end

class Test2 < Test::Unit::TestCase
  def self.name
    "same"
  end

  def test_value
    assert_equal(1, 2)
  end
end
        SCRIPT
      end

      def test_sub_test_case
        assert_equal([
                       ["Failure: test_value(TestParent::same)"],
                       "2 tests, 2 assertions, 1 failures, 0 errors",
                     ],
                     run_test_script(<<-SCRIPT))
class TestParent < Test::Unit::TestCase
  sub_test_case("same") do
    def test_value
      assert_equal(1, 1)
    end
  end

  sub_test_case("same") do
    def test_value
      assert_equal(1, 2)
    end
  end
end
        SCRIPT
      end
    end
  end
end
