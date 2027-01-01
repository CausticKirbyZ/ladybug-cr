require "../src/ladybug-cr"

Ladybug::Database.open("test.db") do |db|
  db.connect do |conn|
    conn.execute("CREATE NODE TABLE Item(id INT64 PRIMARY KEY)")
    conn.transaction do |tx|
      tx.execute("CREATE (:Item {id: 1})")
      tx.execute("CREATE (:Item {id: 2})")
    end
    puts conn.scalar("MATCH (i:Item) RETURN count(i)").as_i64
  end
end
