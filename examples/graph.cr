require "../src/ladybug-cr"

Ladybug::Database.open do |db|
  db.connect do |conn|
    conn.execute("CREATE NODE TABLE Person(name STRING PRIMARY KEY)")
    conn.execute("CREATE REL TABLE Knows(FROM Person TO Person, since INT64)")
    conn.execute("CREATE (:Person {name: 'Alice'})-[:Knows {since: 2019}]->(:Person {name: 'Bob'})")

    row = conn.query_one("MATCH (a:Person)-[r:Knows]->(b:Person) RETURN a, r, b")
    from = row["a"].as_node
    to = row["b"].as_node
    edge = row["r"].as_relationship
    puts "#{from["name"].as_s} has known #{to["name"].as_s} since #{edge["since"].as_i64}."
  end
end
