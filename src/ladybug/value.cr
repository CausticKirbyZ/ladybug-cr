require "uuid"
require "./types/*"

module Ladybug
  # A database value copied into Crystal memory.
  struct Value
    alias Map = Array(Tuple(Value, Value))
    alias Raw = Nil | Bool | Int8 | Int16 | Int32 | Int64 | Int128 | UInt8 | UInt16 | UInt32 | UInt64 |
                Float32 | Float64 | String | Bytes | Time | UUID | Interval | InternalID |
                Array(Value) | Hash(String, Value) | Map | Node | Relationship | Path

    getter raw : Raw

    def initialize(@raw : Raw)
    end

    # Whether this value represents NULL in the database.
    def null? : Bool
      @raw.nil?
    end

    # Accessors use exact Crystal types. A `?` accessor returns nil for a NULL
    # or a different type. An `_or_nil` accessor accepts NULL and otherwise
    # requires the requested type.
    {% for accessor, type in {
                               s: String, bool: Bool, i8: Int8, i16: Int16, i32: Int32, i64: Int64, i128: Int128,
                               u8: UInt8, u16: UInt16, u32: UInt32, u64: UInt64, f32: Float32, f64: Float64,
                               bytes: Bytes, time: Time, uuid: UUID, interval: Interval, internal_id: InternalID,
                               list: Array(Value), struct: Hash(String, Value), map: Map,
                               node: Node, relationship: Relationship, path: Path,
                             } %}
      def as_{{accessor.id}} : {{type}}
        value = @raw.as?({{type}})
        return value unless value.nil?

        raise ConversionError.new("Expected #{{{type.stringify}}}, got #{@raw.class}")
      end

      def as_{{accessor.id}}? : {{type}}?
        @raw.as?({{type}})
      end

      def as_{{accessor.id}}_or_nil : {{type}}?
        as_{{accessor.id}} unless null?
      end
    {% end %}
  end
end
