require "./spec_helper"

describe Ladybug::Connection do
  it "yields results and returns first-row and scalar snapshots" do
    Ladybug::Database.open do |database|
      database.connect do |connection|
        saved = connection.query("UNWIND [1, 2] AS n RETURN n + $increment AS total", {increment: 10_i64}) do |result|
          result.map { |row| row["total"].as_i64 }.should eq([11, 12])
          result
        end
        saved.closed?.should be_true
        row = connection.query_one("RETURN 5 AS number, 'test' AS text")
        row["number"].as_i64.should eq(5)
        row["text"].as_s.should eq("test")
        connection.scalar("RETURN $number", {"number" => 8_i64}).as_i64.should eq(8)
        expect_raises(Enumerable::EmptyError) { connection.query_one("UNWIND [] AS n RETURN n") }
      end
    end
  end

  it "keeps the connection open while there is an open result or statement" do
    Ladybug::Database.open do |database|
      first = database.connect
      second = database.connect
      begin
        first.query("RETURN 1") do |result|
          expect_raises(Ladybug::ConnectionError, /open results/) { first.close }
          result.first[0].as_i64.should eq(1)
        end
        first.prepare("RETURN 2") do |statement|
          expect_raises(Ladybug::ConnectionError, /statements/) { first.close }
          statement.query { |result| result.first[0].as_i64.should eq(2) }
        end
      ensure
        first.close
        second.close
      end

      first.close
      first.closed?.should be_true
      expect_raises(Ladybug::ClosedError) { first.query("RETURN 1") }
      expect_raises(Ladybug::ClosedError) { first.prepare("RETURN 1") }
      expect_raises(Ladybug::ClosedError) { first.interrupt }
    end
  end

  it "reports query errors and rejects NUL in query text" do
    Ladybug::Database.open do |database|
      database.connect do |connection|
        expect_raises(Ladybug::QueryError, /Parser/) { connection.query("RETURN") }
        expect_raises(ArgumentError, /NUL/) { connection.query("RETURN 1\0 unexpected") }
        connection.execute("RETURN 1")
      end
    end
  end

  it "configures execution threads and times out a costly query" do
    Ladybug::Database.open(config: Ladybug::Config.new(max_num_threads: 2)) do |database|
      database.connect do |connection|
        connection.max_num_threads.should eq(2)
        connection.max_num_threads = 1
        connection.max_num_threads.should eq(1)
        connection.max_num_threads = 0
        connection.max_num_threads.should eq(2)
        connection.query_timeout = 5.milliseconds
        expect_raises(Ladybug::QueryError, /Interrupted/) do
          connection.execute("UNWIND range(1, 10000) AS a UNWIND range(1, 10000) AS b RETURN sum(a * b)")
        end
        connection.query_timeout = 0
        connection.interrupt
        connection.scalar("RETURN 1").as_i64.should eq(1)
      end
    end
  end
end
