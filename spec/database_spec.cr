require "file_utils"
require "./spec_helper"

describe Ladybug::Database do
  it "closes scoped databases and connections even if the block raises" do
    database : Ladybug::Database? = nil
    connection : Ladybug::Connection? = nil

    expect_raises(Exception, "leave database scope") do
      Ladybug::Database.open do |db|
        database = db
        db.connect do |conn|
          connection = conn
          conn.scalar("RETURN 1").as_i64.should eq(1)
          raise "leave database scope"
        end
      end
    end

    connection.not_nil!.closed?.should be_true
    database.not_nil!.closed?.should be_true
  end

  it "rejects closing with open connections and allows repeated close" do
    database = Ladybug::Database.new
    begin
      database.connect do |connection|
        expect_raises(Ladybug::DatabaseError, /open connections/) { database.close }
        database.closed?.should be_false
        connection.scalar("RETURN 1").as_i64.should eq(1)
      end
    ensure
      database.close
    end

    database.close
    database.closed?.should be_true
    expect_raises(Ladybug::ClosedError) { database.connect }
  end

  it "provides native defaults and preserves deliberate config overrides" do
    defaults = Ladybug::Config.new
    native = LibLbug.default_system_config
    defaults.buffer_pool_size.should eq(native.buffer_pool_size)
    defaults.max_num_threads.should eq(native.max_num_threads)
    defaults.read_only.should eq(native.read_only)

    config = Ladybug::Config.new(buffer_pool_size: 64 * 1024 * 1024, max_num_threads: 2, auto_checkpoint: false)
    config.buffer_pool_size.should eq(64 * 1024 * 1024)
    config.auto_checkpoint.should be_false
    Ladybug::Database.open(config: config) do |database|
      database.connect { |connection| connection.max_num_threads.should eq(2) }
    end
  end

  it "reopens a persistent database in read-only mode" do
    directory = File.tempname("ladybug-cr-", nil)
    Dir.mkdir(directory)
    begin
      path = File.join(directory, "test.lbug")
      Ladybug::Database.open(path) do |database|
        database.connect do |connection|
          connection.execute("CREATE NODE TABLE Item (id INT64 PRIMARY KEY)")
          connection.execute("CREATE (:Item {id: 42})")
        end
      end

      Ladybug::Database.open(path, Ladybug::Config.new(read_only: true)) do |database|
        database.connect do |connection|
          connection.scalar("MATCH (item:Item) RETURN item.id").as_i64.should eq(42)
          expect_raises(Ladybug::QueryError) { connection.execute("CREATE (:Item {id: 43})") }
        end
      end
    ensure
      FileUtils.rm_r(directory)
    end
  end

  it "reports failed opens and rejects NUL in a database path" do
    expect_raises(Ladybug::DatabaseError) do
      Ladybug::Database.new(config: Ladybug::Config.new(read_only: true))
    end
    expect_raises(ArgumentError, /NUL/) { Ladybug::Database.new(":memory:\0unexpected") }
  end
end
