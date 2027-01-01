require "json"
require "./spec_helper"

private class MappedPerson
  include Ladybug::Serializable
  include JSON::Serializable

  property name : String
  property age : Int64
  property email : String?

  def initialize(@name, @age, @email = nil)
  end
end

private module ScoreConverter
  def self.from_ladybug(value : Ladybug::Value) : Int32
    value.as_s.to_i
  end

  def self.to_ladybug(score : Int32) : String
    score.to_s
  end
end

private struct MappedProfile
  include Ladybug::Serializable

  @[Ladybug::Field(key: "full_name")]
  getter name : String
  @[Ladybug::Field(ignore: true)]
  getter cached : Bool = false
  getter active : Bool = true
  getter language : String? = "en"
  @[Ladybug::Field(converter: ScoreConverter)]
  getter score : Int32?
end

private struct MappedKnows
  include Ladybug::Serializable
  getter since : Int64
end

private class MappedFriendship
  include Ladybug::Serializable
  getter source : MappedPerson
  getter edge : MappedKnows
  getter target : MappedPerson?
end

private class MappedTeam
  include Ladybug::Serializable
  getter manager : MappedPerson?
  getter members : Array(MappedPerson)
  getter roles : Array(String?)
  getter counts : Hash(String, Int64)
end

private def with_people(&)
  Ladybug::Database.open do |db|
    db.connect do |conn|
      conn.execute("CREATE NODE TABLE Person(name STRING PRIMARY KEY, age INT64, email STRING)")
      conn.prepare("CREATE (:Person {name: $name, age: $age, email: $email})") do |stmt|
        stmt.execute(MappedPerson.new("Anaïs", 26_i64).to_params)
        stmt.execute(MappedPerson.new("Bo", 30_i64, "bo@example.com").to_params)
      end
      yield conn
    end
  end
end

describe Ladybug::Serializable do
  it "maps qualified properties into independent models and binds them as parameters" do
    people = with_people do |conn|
      conn.query_all("MATCH (p:Person) RETURN p.* ORDER BY p.age", as: MappedPerson)
    end
    people.should be_a(Array(MappedPerson))
    people.map(&.name).should eq(["Anaïs", "Bo"])
    people.first.email.should be_nil
    people.last.email.should eq("bo@example.com")
    people.last.age.should eq(30_i64)
    people.first.name = "Changed"
    people.last.name.should eq("Bo")
  end

  it "maps a single graph object and coexists with JSON::Serializable" do
    with_people do |conn|
      person = conn.query_one("MATCH (p:Person {name: 'Bo'}) RETURN p", as: MappedPerson)
      person.name.should eq("Bo")
      MappedPerson.from_json(person.to_json).to_params.should eq(person.to_params)
      conn.query_one("RETURN {name: 'Al', age: 17} AS person", as: MappedPerson).age.should eq(17)
    end
  end

  it "supports typed first rows, repeated prepared execution and empty results" do
    with_people do |conn|
      cypher = "MATCH (p:Person) WHERE p.name = $name RETURN p.*"
      conn.query_one(cypher, {name: "Bo"}, as: MappedPerson).age.should eq(30)
      conn.query_all(cypher, {name: "nobody"}, as: MappedPerson).should be_empty
      expect_raises(Enumerable::EmptyError) { conn.query_one(cypher, {name: "nobody"}, as: MappedPerson) }
      conn.prepare(cypher) do |stmt|
        stmt.query_one({"name" => "Bo"}, as: MappedPerson).age.should eq(30)
        stmt.query_all({name: "Anaïs"}, as: MappedPerson).map(&.age).should eq([26])
        stmt.query_all({name: "nobody"}, as: MappedPerson).should be_empty
      end
    end
  end

  it "supports defaults, ignored fields, remapped keys, nullable converters and false" do
    with_people do |conn|
      row = conn.query_one("RETURN 'Bo' AS full_name, true AS cached, '17' AS score")
      profile = row.to_model(MappedProfile)
      profile.name.should eq("Bo")
      profile.cached.should be_false
      profile.active.should be_true
      profile.language.should eq("en")
      profile.score.should eq(17)
      profile.to_params.should eq({"full_name" => "Bo", "active" => true, "language" => "en", "score" => "17"})
      query = "RETURN $full_name AS full_name, $active AS active, $language AS language, $score AS score"
      conn.query_one(query, profile.to_params, as: MappedProfile).should eq(profile)
      profile = MappedProfile.from_row(conn.query_one("RETURN 'Al' AS full_name, false AS active, NULL AS language, NULL AS score"))
      profile.active.should be_false
      profile.language.should be_nil
      profile.score.should be_nil
      profile.to_params["score"].should be_nil
    end
  end

  it "maps nodes and relationships both directly and as nested fields" do
    with_people do |conn|
      conn.execute("CREATE REL TABLE Knows(FROM Person TO Person, since INT64)")
      conn.execute("MATCH (a:Person {name: 'Anaïs'}), (b:Person {name: 'Bo'}) CREATE (a)-[:Knows {since: 2019}]->(b)")
      row = conn.query_one("MATCH (a:Person)-[r:Knows]->(b:Person) RETURN a AS source, r AS edge, b AS target")
      row["source"].as_node.to_model(MappedPerson).age.should eq(26)
      row["edge"].as_relationship.to_model(MappedKnows).since.should eq(2019)
      friendship = row.to_model(MappedFriendship)
      friendship.source.name.should eq("Anaïs")
      friendship.target.not_nil!.email.should eq("bo@example.com")
      friendship.edge.since.should eq(2019)
      expect_raises(Ladybug::BindingError, /source/) { friendship.to_params }
    end
  end

  it "recursively maps STRUCT and LIST values" do
    with_people do |conn|
      team = conn.query_one(<<-CYPHER, as: MappedTeam)
        RETURN {name:'Anaïs', age:26} AS manager,
               [{name:'Bo', age:30}, {name:'Al', age:21}] AS members,
               ['lead', NULL] AS roles, {people:2} AS counts
        CYPHER
      team.manager.not_nil!.name.should eq("Anaïs")
      team.members.map(&.age).should eq([30, 21])
      team.members.first.email.should be_nil
      team.roles.should eq(["lead", nil])
      team.counts.should eq({"people" => 2})
    end
  end

  it "prefers exact aliases, and reports ambiguous, missing, null and mistyped fields" do
    with_people do |conn|
      q = "MATCH (a:Person), (b:Person) RETURN a.name, b.name, a.age"
      expect_raises(Ladybug::ConversionError, /Ambiguous.*name/) { conn.query_one(q, as: MappedPerson) }
      conn.query_one(q + ", 'chosen' AS name", as: MappedPerson).name.should eq("chosen")
      expect_raises(Ladybug::ConversionError, /Missing.*age/) { conn.query_one("RETURN 'A' AS name", as: MappedPerson) }
      expect_raises(Ladybug::ConversionError, /age.*Nil/) { conn.query_all("RETURN 'A' AS name, NULL AS age", as: MappedPerson) }
      expect_raises(Ladybug::ConversionError, /age.*Int64.*String/) { conn.query_all("RETURN 'A' AS name, '1' AS age", as: MappedPerson) }
      expect_raises(Ladybug::ConversionError, /score/) { conn.query_one("RETURN 'A' AS full_name, 'bad' AS score", as: MappedProfile) }
      conn.scalar("RETURN 1").as_i64.should eq(1)
    end
  end
end
