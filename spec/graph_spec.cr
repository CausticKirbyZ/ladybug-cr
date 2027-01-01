require "./spec_helper"

private def create_graph(conn : Ladybug::Connection) : Nil
  conn.execute("CREATE NODE TABLE Person(uid SERIAL PRIMARY KEY, name STRING, tags STRING[])")
  conn.execute("CREATE REL TABLE Knows(FROM Person TO Person, years INT16)")
  conn.execute("CREATE (:Person {name: 'Alex', tags: ['runner']}), (:Person {name: 'Blair'}), (:Person {name: 'Casey'})")
  conn.execute(<<-CYPHER)
    MATCH (a:Person {name: 'Alex'}), (b:Person {name: 'Blair'}), (c:Person {name: 'Casey'})
    CREATE (a)-[:Knows {years: 5}]->(b), (b)-[:Knows {years: 2}]->(c)
    CYPHER
end

describe "Ladybug graph values" do
  it "copies node and relationship metadata, endpoints, and typed properties" do
    row = Ladybug::Database.open do |db|
      db.connect do |conn|
        create_graph(conn)
        conn.query_one(<<-CYPHER)
          MATCH (a:Person {name: 'Alex'})-[r:Knows]->(b:Person)
          RETURN a, r, b, id(a) AS source, id(r) AS edge
          CYPHER
      end
    end

    source = row[0].as_node
    edge = row[1].as_relationship
    destination = row[2].as_node

    source.id.should eq(row["source"].as_internal_id)
    source.label.should eq("Person")
    source["uid"].as_i64.should be >= 0_i64
    source["name"].as_s.should eq("Alex")
    source["tags"].as_list.map(&.as_s).should eq(["runner"])
    source["absent"]?.should be_nil
    destination["tags"]?.not_nil!.null?.should be_true
    expect_raises(KeyError) { source["absent"] }

    edge.id.should eq(row["edge"].as_internal_id)
    edge.label.should eq("Knows")
    edge.src_id.should eq(source.id)
    edge.dst_id.should eq(destination.id)
    edge["years"].as_i16.should eq(5_i16)
    edge["absent"]?.should be_nil
  end

  it "copies a multi-hop path in traversal order" do
    path = Ladybug::Database.open do |db|
      db.connect do |conn|
        create_graph(conn)
        conn.scalar(<<-CYPHER).as_path
          MATCH p = (a:Person {name: 'Alex'})-[:Knows*2..2]->(c:Person {name: 'Casey'})
          RETURN p
          CYPHER
      end
    end

    path.nodes.map { |node| node["name"].as_s }.should eq(["Alex", "Blair", "Casey"])
    path.relationships.map { |edge| edge["years"].as_i16 }.should eq([5_i16, 2_i16])
    path.relationships.map(&.src_id).should eq(path.nodes[0, 2].map(&.id))
    path.relationships.map(&.dst_id).should eq(path.nodes[1, 2].map(&.id))
  end
end
