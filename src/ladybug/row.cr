module Ladybug
  # A snapshot of one row. Its values remain valid after the result closes.
  class Row
    include Enumerable(Value)

    # :nodoc:
    def initialize(@names : Array(String), @values : Array(Value))
    end

    def size : Int32
      @values.size
    end

    def [](index : Int) : Value
      @values[index]
    end

    def []?(index : Int) : Value?
      @values[index]?
    end

    # Looks up a column by its exact name. For repeated names use the index.
    def [](name : String) : Value
      self[name]? || raise KeyError.new("Unknown column: #{name}")
    end

    def []?(name : String) : Value?
      @names.index(name).try { |index| @values[index] }
    end

    def each(& : Value ->) : Nil
      @values.each { |value| yield value }
    end

    def to_h : Hash(String, Value)
      @names.zip(@values).to_h
    end
  end
end
