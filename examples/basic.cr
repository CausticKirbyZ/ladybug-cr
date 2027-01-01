require "../src/ladybug-cr"

Ladybug::Database.open("test.db") do |db|
  db.connect do |conn|
    conn.execute("CREATE NODE TABLE Person(name STRING, age INT64, PRIMARY KEY(name))")
    conn.prepare("CREATE (:Person {name: $name, age: $age})") do |insert|
      insert.execute({name: "Alice", age: 30_i64})
      insert.execute({name: "Bob", age: 42_i64})
    end

    conn.query("MATCH (p:Person) WHERE p.age >= $age RETURN p.name AS name ORDER BY name", {age: 35_i64}) do |result|
      result.each { |row| puts row["name"].as_s }
    end
  end
end
