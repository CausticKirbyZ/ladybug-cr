require "./spec_helper"

describe Ladybug::Result do
  it "exposes metadata and yields stable rows on a single pass" do
    rows = Ladybug::Database.open do |db|
      db.connect do |conn|
        conn.query("UNWIND [2, 1] AS n RETURN n, 'hi' AS greeting ORDER BY n") do |result|
          result.column_count.should eq(2)
          result.column_names.should eq(["n", "greeting"])
          result.column_types.should eq([Ladybug::DataType::Int64, Ladybug::DataType::String])
          result.row_count.should eq(2_u64)
          result.compiling_time.should be >= Time::Span.zero
          result.execution_time.should be >= Time::Span.zero
          result.to_a.tap { result.to_a.should be_empty }
        end
      end
    end
    rows.map { |row| row[0].as_i64 }.should eq([1, 2])
    rows.first["greeting"].as_s.should eq("hi")
    rows.first.to_h["n"].as_i64.should eq(1)
    rows.first.size.should eq(2)
    rows.first.to_a.size.should eq(2)
    rows.first["missing"]?.should be_nil
    rows.first[2]?.should be_nil
    expect_raises(KeyError) { rows.first["missing"] }
    expect_raises(IndexError) { rows.first[2] }
  end

  it "keeps column metadata on empty results" do
    Ladybug::Database.open do |db|
      db.connect do |conn|
        conn.query("RETURN 1 AS i LIMIT 0") do |result|
          result.column_names.should eq(["i"])
          result.row_count.should eq(0)
          result.to_a.should be_empty
        end
      end
    end
  end

  it "cleans up on early exit, exceptions, and repeated close" do
    Ladybug::Database.open do |db|
      db.connect do |conn|
        25.times do
          conn.query("UNWIND [1, 2, 3] AS n RETURN n") { |r| r.each { break } }
          expect_raises(Ladybug::QueryError) { conn.execute("RETURN unbound_variable") }
        end
        expect_raises(Exception, "consumer failed") do
          conn.query("RETURN 1") { |r| r.each { raise "consumer failed" } }
        end
        result = conn.query("RETURN 3")
        result.first[0].as_i64.should eq(3)
        result.close
        result.close
        result.closed?.should be_true
        expect_raises(Ladybug::ClosedError) { result.column_names }
        expect_raises(Ladybug::ClosedError) { result.to_a }
      end
    end
  end

  it "reports errors from later statements" do
    Ladybug::Database.open do |db|
      db.connect do |conn|
        expect_raises(Ladybug::QueryError) { conn.execute("RETURN 1; RETURN missing;") }
        conn.scalar("RETURN 1; RETURN 2").as_i64.should eq(1)
      end
    end
  end
end
