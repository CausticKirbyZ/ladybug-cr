require "./value"

module Ladybug
  # :nodoc:
  module Converter
    extend self

    private alias TypeId = LibLbug::DataTypeId

    private macro read_native(method, *arguments)
      Native.check(LibLbug.{{method.id}}({{arguments.splat}}, out %result),
        ConversionError, {{method.stringify}})
      %result
    end

    # Child getters fill a caller-owned wrapper around a C++-owned value.
    private macro read_child(method, *arguments)
      %child = read_native({{method}}, {{arguments.splat}})
      convert(pointerof(%child))
    end

    def convert(pointer : LibLbug::Value*) : Value
      if pointer.null? || pointer.value._value.null?
        raise ConversionError.new("Invalid native value")
      end
      return Value.new(nil) if LibLbug.value_is_null(pointer)

      LibLbug.value_get_data_type(pointer, out type)
      if type._data_type.null?
        raise ConversionError.new("Could not read the native value's type")
      end

      begin
        type_id = LibLbug.data_type_get_id(pointerof(type))
        Value.new(convert_raw(pointer, pointerof(type), type_id))
      ensure
        LibLbug.data_type_destroy(pointerof(type))
      end
    end

    private def convert_raw(pointer : LibLbug::Value*, type : LibLbug::LogicalType*,
                            type_id : TypeId) : Value::Raw
      case type_id
      when TypeId::Bool   then read_native(value_get_bool, pointer)
      when TypeId::Int8   then read_native(value_get_int8, pointer)
      when TypeId::Int16  then read_native(value_get_int16, pointer)
      when TypeId::Int32  then read_native(value_get_int32, pointer)
      when TypeId::Int64  then read_native(value_get_int64, pointer)
      when TypeId::UInt8  then read_native(value_get_uint8, pointer)
      when TypeId::UInt16 then read_native(value_get_uint16, pointer)
      when TypeId::UInt32 then read_native(value_get_uint32, pointer)
      when TypeId::UInt64 then read_native(value_get_uint64, pointer)
      when TypeId::Int128
        number = read_native(value_get_int128, pointer)
        (number.high.to_i128 << 64) | number.low.to_i128
      when TypeId::Serial
        # The integer getter checks specifically for INT64. SERIAL has its own type ID.
        Native.string(LibLbug.value_to_string(pointer)).to_i64
      when TypeId::Float  then read_native(value_get_float, pointer)
      when TypeId::Double then read_native(value_get_double, pointer)
      when TypeId::String then Native.string(read_native(value_get_string, pointer))
      when TypeId::Uuid   then UUID.new(Native.string(read_native(value_get_uuid, pointer)))
      when TypeId::Blob   then read_blob(pointer)
      when TypeId::Date
        date = read_native(value_get_date, pointer)
        Time.unix(date.days.to_i64 * 86_400)
      when TypeId::Timestamp    then timestamp_from_microseconds(read_native(value_get_timestamp, pointer).value)
      when TypeId::TimestampTz  then timestamp_from_microseconds(read_native(value_get_timestamp_tz, pointer).value)
      when TypeId::TimestampNs  then Time.unix_ns(read_native(value_get_timestamp_ns, pointer).value)
      when TypeId::TimestampMs  then Time.unix_ms(read_native(value_get_timestamp_ms, pointer).value)
      when TypeId::TimestampSec then Time.unix(read_native(value_get_timestamp_sec, pointer).value)
      when TypeId::Interval
        interval = read_native(value_get_interval, pointer)
        Interval.new(interval.months, interval.days, interval.micros)
      when TypeId::InternalId
        id = read_native(value_get_internal_id, pointer)
        InternalID.new(id.table_id, id.offset)
      when TypeId::List
        size = read_native(value_get_list_size, pointer)
        read_list(pointer, size)
      when TypeId::Array
        size = read_native(data_type_get_num_elements_in_array, type)
        read_list(pointer, size)
      when TypeId::Struct       then read_struct(pointer)
      when TypeId::Map          then read_map(pointer)
      when TypeId::Node         then read_node(pointer)
      when TypeId::Rel          then read_relationship(pointer)
      when TypeId::RecursiveRel then read_path(pointer)
      else
        raise UnsupportedTypeError.new("Unsupported native value type #{type_id.to_s.underscore.upcase} (#{type_id.value})")
      end
    rescue error : ArgumentError | OverflowError
      raise ConversionError.new("Could not convert #{type_id}: #{error.message}", cause: error)
    end

    private def timestamp_from_microseconds(micros : Int64) : Time
      seconds, remainder = micros.divmod(1_000_000)
      Time.unix(seconds) + remainder.microseconds
    end

    private def read_blob(pointer : LibLbug::Value*) : Bytes
      state = LibLbug.value_get_blob(pointer, out data, out length)
      begin
        Native.check(state, ConversionError, "value_get_blob")
        return Bytes.new(0) if length.zero?
        raise ConversionError.new("Missing native blob data") if data.null?

        Bytes.new(data, length.to_i).dup
      ensure
        LibLbug.destroy_blob(data)
      end
    end

    private def read_list(pointer : LibLbug::Value*, size : UInt64) : Array(Value)
      Array(Value).new(size.to_i) do |index|
        read_child(value_get_list_element, pointer, index.to_u64)
      end
    end

    private def read_struct(pointer : LibLbug::Value*) : Hash(String, Value)
      size = read_native(value_get_struct_num_fields, pointer)
      fields = {} of String => Value
      size.times do |index|
        name = Native.string(read_native(value_get_struct_field_name, pointer, index))
        fields[name] = read_child(value_get_struct_field_value, pointer, index)
      end
      fields
    end

    private def read_map(pointer : LibLbug::Value*) : Value::Map
      size = read_native(value_get_map_size, pointer)
      Value::Map.new(size.to_i) do |index|
        key = read_child(value_get_map_key, pointer, index.to_u64)
        value = read_child(value_get_map_value, pointer, index.to_u64)
        {key, value}
      end
    end

    private def read_node(pointer : LibLbug::Value*) : Node
      id = read_child(node_val_get_id_val, pointer).as_internal_id
      label = read_child(node_val_get_label_val, pointer).as_s
      Node.new(id, label, read_properties(pointer, node))
    end

    private def read_relationship(pointer : LibLbug::Value*) : Relationship
      id = read_child(rel_val_get_id_val, pointer).as_internal_id
      label = read_child(rel_val_get_label_val, pointer).as_s
      src_id = read_child(rel_val_get_src_id_val, pointer).as_internal_id
      dst_id = read_child(rel_val_get_dst_id_val, pointer).as_internal_id
      Relationship.new(id, label, src_id, dst_id, read_properties(pointer, rel))
    end

    private macro read_properties(pointer, prefix)
      %size = read_native({{prefix.id}}_val_get_property_size, {{pointer}})
      %properties = {} of String => Value
      %size.times do |%index|
        %name = Native.string(read_native({{prefix.id}}_val_get_property_name_at, {{pointer}}, %index))
        %properties[%name] = read_child({{prefix.id}}_val_get_property_value_at, {{pointer}}, %index)
      end
      %properties
    end

    private def read_path(pointer : LibLbug::Value*) : Path
      nodes = read_child(value_get_recursive_rel_node_list, pointer).as_list.map(&.as_node)
      relationships = read_child(value_get_recursive_rel_rel_list, pointer).as_list.map(&.as_relationship)
      Path.new(nodes, relationships)
    end
  end
end
