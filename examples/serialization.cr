require "../src/ladybug-cr"

class Person
  include Ladybug::Serializable

  property name : String
  property age : Int64
  property email : String?

  def initialize(@name, @age, @email = nil)
  end
end

Ladybug::Database.open do |db|
  db.connect do |conn|
    conn.execute("CREATE NODE TABLE Person(name STRING PRIMARY KEY, age INT64, email STRING)")
    alice = Person.new("Alice", 30_i64)
    conn.execute("CREATE (:Person {name: $name, age: $age, email: $email})", alice.to_params)

    people = conn.query_all("MATCH (p:Person) RETURN p.*", as: Person)
    people.each { |person| puts "#{person.name} is #{person.age}" }

    person = conn.query_one("MATCH (p:Person {name: $name}) RETURN p.*", {name: "Alice"}, as: Person)
    puts person.email || "No email"
  end
end
