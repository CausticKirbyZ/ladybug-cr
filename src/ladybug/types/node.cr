module Ladybug
  # A copied node value with its internal ID, label, and properties.
  struct Node
    getter id : InternalID
    getter label : String
    getter properties : Hash(String, Value)

    def initialize(@id, @label, @properties)
    end

    def [](name : String) : Value
      @properties[name]
    end

    def []?(name : String) : Value?
      @properties[name]?
    end
  end
end
