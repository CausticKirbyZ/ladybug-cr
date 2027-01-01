require "./spec_helper"

describe "Ladybug transactions" do
  it "commits and returns the block's value" do
    Ladybug::Database.open do |database|
      database.connect do |connection|
        connection.execute("CREATE NODE TABLE Item (id INT64 PRIMARY KEY)")
        id = connection.transaction do |tx|
          tx.should be(connection)
          tx.execute("CREATE (:Item {id: $id})", {id: 42_i64})
          tx.scalar("MATCH (item:Item) RETURN item.id").as_i64
        end
        id.should eq(42)
        connection.scalar("MATCH (item:Item) RETURN item.id").as_i64.should eq(42)
      end
    end
  end

  it "rolls back when the block raises and preserves the original error" do
    Ladybug::Database.open do |database|
      database.connect do |connection|
        connection.execute("CREATE NODE TABLE Item (id INT64 PRIMARY KEY)")
        error = Exception.new("cancelled")
        raised = expect_raises(Exception, "cancelled") do
          connection.transaction do |tx|
            tx.execute("CREATE (:Item {id: 42})")
            raise error
          end
        end
        raised.should be(error)
        connection.scalar("MATCH (item:Item) RETURN count(item)").as_i64.should eq(0)

        expect_raises(Ladybug::QueryError, /[Dd]uplicate/) do
          connection.transaction do |tx|
            tx.execute("CREATE (:Item {id: 42})")
            tx.execute("CREATE (:Item {id: 42})")
          end
        end
        connection.scalar("MATCH (item:Item) RETURN count(item)").as_i64.should eq(0)
      end
    end
  end

  it "rejects nested transactions without disturbing the outer block" do
    Ladybug::Database.open do |database|
      database.connect do |connection|
        connection.transaction do |tx|
          expect_raises(Ladybug::TransactionError, /active transaction/) { tx.transaction { raise "unreachable" } }
          expect_raises(Ladybug::ConnectionError, /active operations/) { tx.close }
          tx.scalar("RETURN 1").as_i64.should eq(1)
        end

        connection.transaction(read_only: true) do |tx|
          tx.scalar("RETURN 2").as_i64.should eq(2)
        end
      end
    end
  end

  it "prevents rescued native errors from allowing auto-committed writes" do
    Ladybug::Database.open do |database|
      database.connect do |connection|
        connection.execute("CREATE NODE TABLE Item (id INT64 PRIMARY KEY)")
        expect_raises(Ladybug::TransactionError, /aborted/) do
          connection.transaction do |tx|
            tx.execute("CREATE (:Item {id: 42})")
            expect_raises(Ladybug::QueryError) { tx.execute("CREATE (:Item {id: 42})") }
            expect_raises(Ladybug::TransactionError, /aborted/) { tx.execute("CREATE (:Item {id: 43})") }
          end
        end
        connection.scalar("MATCH (item:Item) RETURN count(item)").as_i64.should eq(0)
      end
    end
  end

  it "rolls back when the block breaks" do
    Ladybug::Database.open do |database|
      database.connect do |connection|
        connection.execute("CREATE NODE TABLE Item (id INT64 PRIMARY KEY)")
        outcome = connection.transaction do |tx|
          tx.execute("CREATE (:Item {id: 42})")
          break :cancelled
        end
        outcome.should eq(:cancelled)
        connection.scalar("MATCH (item:Item) RETURN count(item)").as_i64.should eq(0)
      end
    end
  end

  it "rejects queries from other fibers during a transaction" do
    Ladybug::Database.open do |database|
      database.connect do |connection|
        connection.transaction do |tx|
          errors = Channel(Exception?).new
          spawn do
            begin
              tx.execute("RETURN 1")
              errors.send(nil)
            rescue ex
              errors.send(ex)
            end
          end

          error = errors.receive
          error.should be_a(Ladybug::TransactionError)
          error.not_nil!.message.not_nil!.should contain("another fiber")
          tx.scalar("RETURN 2").as_i64.should eq(2)
        end
      end
    end
  end
end
