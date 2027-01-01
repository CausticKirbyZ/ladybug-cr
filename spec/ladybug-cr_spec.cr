require "./spec_helper"

describe Ladybug do
  it "runs a Cypher query in an embedded database" do
    Ladybug::Database.open(":memory:") do |db|
      db.connect do |conn|
        conn.scalar("RETURN 42").as_i64.should eq(42_i64)
      end
    end
  end

  it "makes inserted, updated, and deleted nodes visible across connections" do
    Ladybug::Database.open do |db|
      db.connect do |writer|
        writer.execute("CREATE NODE TABLE Person(name STRING PRIMARY KEY, age INT64)")
        db.connect do |reader|
          person = {name: "Anaïs", age: 29_i64}
          writer.execute("CREATE (:Person {name: $name, age: $age})", person)
          read_age = "MATCH (p:Person {name: $name}) RETURN p.age"
          key = {name: person[:name]}
          reader.scalar(read_age, key).as_i64.should eq(29)
          writer.execute("MATCH (p:Person {name: $name}) SET p.age = p.age + 1", key)
          reader.scalar(read_age, key).as_i64.should eq(30)
          writer.execute("MATCH (p:Person {name: $name}) DELETE p", key)
          reader.scalar("MATCH (p:Person) RETURN count(p)").as_i64.should eq(0)
        end
      end
    end
  end

  it "prevents shallow copies from owning the same native handle twice" do
    Ladybug::Database.open do |db|
      db.connect do |conn|
        conn.prepare("RETURN 42") do |stmt|
          stmt.query do |result|
            {db, conn, stmt, result}.each do |resource|
              expect_raises(Ladybug::Error, /Cannot duplicate/) { resource.dup }
            end
            result.first[0].as_i64.should eq(42)
          end
        end
      end
    end
  end
end
