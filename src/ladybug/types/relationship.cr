module Ladybug
  # A copied relationship value with its source and destination node IDs.
  struct Relationship
    getter id : InternalID
    getter label : String
    getter src_id : InternalID
    getter dst_id : InternalID
    getter properties : Hash(String, Value)

    def initialize(@id, @label, @src_id, @dst_id, @properties)
    end

    def [](name : String) : Value
      @properties[name]
    end

    def []?(name : String) : Value?
      @properties[name]?
    end
  end
end
