# :nodoc:
# System liblbug, verified against the installed Ladybug 0.24.1 <lbug.h>.
@[Link("lbug")]
lib LibLbug
  enum DataTypeId
    Any          =  0
    Node         = 10
    Rel          = 11
    RecursiveRel = 12
    Serial       = 13
    Bool         = 22
    Int64        = 23
    Int32        = 24
    Int16        = 25
    Int8         = 26
    UInt64       = 27
    UInt32       = 28
    UInt16       = 29
    UInt8        = 30
    Int128       = 31
    Double       = 32
    Float        = 33
    Date         = 34
    Timestamp    = 35
    TimestampSec = 36
    TimestampMs  = 37
    TimestampNs  = 38
    TimestampTz  = 39
    Interval     = 40
    Decimal      = 41
    InternalId   = 42
    String       = 50
    Blob         = 51
    List         = 52
    Array        = 53
    Struct       = 54
    Map          = 55
    Union        = 56
    Pointer      = 58
    Uuid         = 59
  end
  enum State
    Success = 0
    Error   = 1
  end

  struct SystemConfig
    buffer_pool_size : UInt64
    max_num_threads : UInt64
    enable_compression : Bool
    read_only : Bool
    max_db_size : UInt64
    auto_checkpoint : Bool
    checkpoint_threshold : UInt64
    throw_on_wal_replay_failure : Bool
    enable_checksums : Bool
    enable_multi_writes : Bool
    enable_default_hash_index : Bool
    physical_plan_pool_per_thread : UInt64
    {% if flag?(:darwin) %}
      thread_qos : UInt32
    {% end %}
  end

  struct Database
    _database : Pointer(Void)
  end

  struct Connection
    _connection : Pointer(Void)
  end

  struct PreparedStatement
    _prepared_statement : Pointer(Void)
    _bound_values : Pointer(Void)
  end

  struct QueryResult
    _query_result : Pointer(Void)
    _is_owned_by_cpp : Bool
  end

  struct FlatTuple
    _flat_tuple : Pointer(Void)
    _is_owned_by_cpp : Bool
  end

  struct LogicalType
    _data_type : Pointer(Void)
  end

  struct Value
    _value : Pointer(Void)
    _is_owned_by_cpp : Bool
  end

  struct InternalId
    table_id : UInt64
    offset : UInt64
  end

  struct Date
    days : Int32
  end

  struct TimestampNs
    value : Int64
  end

  struct TimestampMs
    value : Int64
  end

  struct TimestampSec
    value : Int64
  end

  struct TimestampTz
    value : Int64
  end

  struct Timestamp
    value : Int64
  end

  struct Interval
    months : Int32
    days : Int32
    micros : Int64
  end

  struct QuerySummary
    _query_summary : Pointer(Void)
  end

  struct Int128
    low : UInt64
    high : Int64
  end

  fun database_init = lbug_database_init(database_path : Pointer(UInt8), system_config : SystemConfig, out_database : Pointer(Database)) : State
  fun database_destroy = lbug_database_destroy(database : Pointer(Database)) : Void
  fun default_system_config = lbug_default_system_config : SystemConfig

  fun connection_init = lbug_connection_init(database : Pointer(Database), out_connection : Pointer(Connection)) : State
  fun connection_destroy = lbug_connection_destroy(connection : Pointer(Connection)) : Void
  fun connection_set_max_num_thread_for_exec = lbug_connection_set_max_num_thread_for_exec(connection : Pointer(Connection), num_threads : UInt64) : State
  fun connection_get_max_num_thread_for_exec = lbug_connection_get_max_num_thread_for_exec(connection : Pointer(Connection), out_result : Pointer(UInt64)) : State
  fun connection_query = lbug_connection_query(connection : Pointer(Connection), query : Pointer(UInt8), out_query_result : Pointer(QueryResult)) : State
  fun connection_prepare = lbug_connection_prepare(connection : Pointer(Connection), query : Pointer(UInt8), out_prepared_statement : Pointer(PreparedStatement)) : State
  fun connection_execute = lbug_connection_execute(connection : Pointer(Connection), prepared_statement : Pointer(PreparedStatement), out_query_result : Pointer(QueryResult)) : State
  fun connection_interrupt = lbug_connection_interrupt(connection : Pointer(Connection)) : Void
  fun connection_set_query_timeout = lbug_connection_set_query_timeout(connection : Pointer(Connection), timeout_in_ms : UInt64) : State

  fun prepared_statement_destroy = lbug_prepared_statement_destroy(prepared_statement : Pointer(PreparedStatement)) : Void
  fun prepared_statement_is_success = lbug_prepared_statement_is_success(prepared_statement : Pointer(PreparedStatement)) : Bool
  fun prepared_statement_get_error_message = lbug_prepared_statement_get_error_message(prepared_statement : Pointer(PreparedStatement)) : Pointer(UInt8)
  fun prepared_statement_bind_bool = lbug_prepared_statement_bind_bool(prepared_statement : Pointer(PreparedStatement), param_name : Pointer(UInt8), value : Bool) : State
  fun prepared_statement_bind_int64 = lbug_prepared_statement_bind_int64(prepared_statement : Pointer(PreparedStatement), param_name : Pointer(UInt8), value : Int64) : State
  fun prepared_statement_bind_int32 = lbug_prepared_statement_bind_int32(prepared_statement : Pointer(PreparedStatement), param_name : Pointer(UInt8), value : Int32) : State
  fun prepared_statement_bind_int16 = lbug_prepared_statement_bind_int16(prepared_statement : Pointer(PreparedStatement), param_name : Pointer(UInt8), value : Int16) : State
  fun prepared_statement_bind_int8 = lbug_prepared_statement_bind_int8(prepared_statement : Pointer(PreparedStatement), param_name : Pointer(UInt8), value : Int8) : State
  fun prepared_statement_bind_uint64 = lbug_prepared_statement_bind_uint64(prepared_statement : Pointer(PreparedStatement), param_name : Pointer(UInt8), value : UInt64) : State
  fun prepared_statement_bind_uint32 = lbug_prepared_statement_bind_uint32(prepared_statement : Pointer(PreparedStatement), param_name : Pointer(UInt8), value : UInt32) : State
  fun prepared_statement_bind_uint16 = lbug_prepared_statement_bind_uint16(prepared_statement : Pointer(PreparedStatement), param_name : Pointer(UInt8), value : UInt16) : State
  fun prepared_statement_bind_uint8 = lbug_prepared_statement_bind_uint8(prepared_statement : Pointer(PreparedStatement), param_name : Pointer(UInt8), value : UInt8) : State
  fun prepared_statement_bind_double = lbug_prepared_statement_bind_double(prepared_statement : Pointer(PreparedStatement), param_name : Pointer(UInt8), value : Float64) : State
  fun prepared_statement_bind_float = lbug_prepared_statement_bind_float(prepared_statement : Pointer(PreparedStatement), param_name : Pointer(UInt8), value : Float32) : State
  fun prepared_statement_bind_timestamp = lbug_prepared_statement_bind_timestamp(prepared_statement : Pointer(PreparedStatement), param_name : Pointer(UInt8), value : Timestamp) : State
  fun prepared_statement_bind_string = lbug_prepared_statement_bind_string(prepared_statement : Pointer(PreparedStatement), param_name : Pointer(UInt8), value : Pointer(UInt8)) : State
  fun prepared_statement_bind_value = lbug_prepared_statement_bind_value(prepared_statement : Pointer(PreparedStatement), param_name : Pointer(UInt8), value : Pointer(Value)) : State

  fun query_result_destroy = lbug_query_result_destroy(query_result : Pointer(QueryResult)) : Void
  fun query_result_is_success = lbug_query_result_is_success(query_result : Pointer(QueryResult)) : Bool
  fun query_result_get_error_message = lbug_query_result_get_error_message(query_result : Pointer(QueryResult)) : Pointer(UInt8)
  fun query_result_get_num_columns = lbug_query_result_get_num_columns(query_result : Pointer(QueryResult)) : UInt64
  fun query_result_get_column_name = lbug_query_result_get_column_name(query_result : Pointer(QueryResult), index : UInt64, out_column_name : Pointer(Pointer(UInt8))) : State
  fun query_result_get_column_data_type = lbug_query_result_get_column_data_type(query_result : Pointer(QueryResult), index : UInt64, out_column_data_type : Pointer(LogicalType)) : State
  fun query_result_get_num_tuples = lbug_query_result_get_num_tuples(query_result : Pointer(QueryResult)) : UInt64
  fun query_result_get_query_summary = lbug_query_result_get_query_summary(query_result : Pointer(QueryResult), out_query_summary : Pointer(QuerySummary)) : State
  fun query_result_has_next = lbug_query_result_has_next(query_result : Pointer(QueryResult)) : Bool
  fun query_result_get_next = lbug_query_result_get_next(query_result : Pointer(QueryResult), out_flat_tuple : Pointer(FlatTuple)) : State
  fun query_result_has_next_query_result = lbug_query_result_has_next_query_result(query_result : Pointer(QueryResult)) : Bool
  fun query_result_get_next_query_result = lbug_query_result_get_next_query_result(query_result : Pointer(QueryResult), out_next_query_result : Pointer(QueryResult)) : State

  fun flat_tuple_get_value = lbug_flat_tuple_get_value(flat_tuple : Pointer(FlatTuple), index : UInt64, out_value : Pointer(Value)) : State

  fun data_type_destroy = lbug_data_type_destroy(data_type : Pointer(LogicalType)) : Void
  fun data_type_get_id = lbug_data_type_get_id(data_type : Pointer(LogicalType)) : DataTypeId
  fun data_type_get_num_elements_in_array = lbug_data_type_get_num_elements_in_array(data_type : Pointer(LogicalType), out_result : Pointer(UInt64)) : State

  fun value_create_null = lbug_value_create_null : Pointer(Value)

  fun value_is_null = lbug_value_is_null(value : Pointer(Value)) : Bool
  fun value_create_int128 = lbug_value_create_int128(val_ : Int128) : Pointer(Value)
  fun value_create_timestamp_ns = lbug_value_create_timestamp_ns(val_ : TimestampNs) : Pointer(Value)
  fun value_create_blob = lbug_value_create_blob(data : Pointer(UInt8), length : UInt64) : Pointer(Value)
  fun value_destroy = lbug_value_destroy(value : Pointer(Value)) : Void
  fun value_get_list_size = lbug_value_get_list_size(value : Pointer(Value), out_result : Pointer(UInt64)) : State
  fun value_get_list_element = lbug_value_get_list_element(value : Pointer(Value), index : UInt64, out_value : Pointer(Value)) : State
  fun value_get_struct_num_fields = lbug_value_get_struct_num_fields(value : Pointer(Value), out_result : Pointer(UInt64)) : State
  fun value_get_struct_field_name = lbug_value_get_struct_field_name(value : Pointer(Value), index : UInt64, out_result : Pointer(Pointer(UInt8))) : State
  fun value_get_struct_field_value = lbug_value_get_struct_field_value(value : Pointer(Value), index : UInt64, out_value : Pointer(Value)) : State
  fun value_get_map_size = lbug_value_get_map_size(value : Pointer(Value), out_result : Pointer(UInt64)) : State
  fun value_get_map_key = lbug_value_get_map_key(value : Pointer(Value), index : UInt64, out_key : Pointer(Value)) : State
  fun value_get_map_value = lbug_value_get_map_value(value : Pointer(Value), index : UInt64, out_value : Pointer(Value)) : State
  fun value_get_recursive_rel_node_list = lbug_value_get_recursive_rel_node_list(value : Pointer(Value), out_value : Pointer(Value)) : State
  fun value_get_recursive_rel_rel_list = lbug_value_get_recursive_rel_rel_list(value : Pointer(Value), out_value : Pointer(Value)) : State
  fun value_get_data_type = lbug_value_get_data_type(value : Pointer(Value), out_type : Pointer(LogicalType)) : Void
  fun value_get_bool = lbug_value_get_bool(value : Pointer(Value), out_result : Pointer(Bool)) : State
  fun value_get_int8 = lbug_value_get_int8(value : Pointer(Value), out_result : Pointer(Int8)) : State
  fun value_get_int16 = lbug_value_get_int16(value : Pointer(Value), out_result : Pointer(Int16)) : State
  fun value_get_int32 = lbug_value_get_int32(value : Pointer(Value), out_result : Pointer(Int32)) : State
  fun value_get_int64 = lbug_value_get_int64(value : Pointer(Value), out_result : Pointer(Int64)) : State
  fun value_get_uint8 = lbug_value_get_uint8(value : Pointer(Value), out_result : Pointer(UInt8)) : State
  fun value_get_uint16 = lbug_value_get_uint16(value : Pointer(Value), out_result : Pointer(UInt16)) : State
  fun value_get_uint32 = lbug_value_get_uint32(value : Pointer(Value), out_result : Pointer(UInt32)) : State
  fun value_get_uint64 = lbug_value_get_uint64(value : Pointer(Value), out_result : Pointer(UInt64)) : State
  fun value_get_int128 = lbug_value_get_int128(value : Pointer(Value), out_result : Pointer(Int128)) : State
  fun value_get_float = lbug_value_get_float(value : Pointer(Value), out_result : Pointer(Float32)) : State
  fun value_get_double = lbug_value_get_double(value : Pointer(Value), out_result : Pointer(Float64)) : State
  fun value_get_internal_id = lbug_value_get_internal_id(value : Pointer(Value), out_result : Pointer(InternalId)) : State
  fun value_get_date = lbug_value_get_date(value : Pointer(Value), out_result : Pointer(Date)) : State
  fun value_get_timestamp = lbug_value_get_timestamp(value : Pointer(Value), out_result : Pointer(Timestamp)) : State
  fun value_get_timestamp_ns = lbug_value_get_timestamp_ns(value : Pointer(Value), out_result : Pointer(TimestampNs)) : State
  fun value_get_timestamp_ms = lbug_value_get_timestamp_ms(value : Pointer(Value), out_result : Pointer(TimestampMs)) : State
  fun value_get_timestamp_sec = lbug_value_get_timestamp_sec(value : Pointer(Value), out_result : Pointer(TimestampSec)) : State
  fun value_get_timestamp_tz = lbug_value_get_timestamp_tz(value : Pointer(Value), out_result : Pointer(TimestampTz)) : State
  fun value_get_interval = lbug_value_get_interval(value : Pointer(Value), out_result : Pointer(Interval)) : State
  fun value_get_string = lbug_value_get_string(value : Pointer(Value), out_result : Pointer(Pointer(UInt8))) : State
  fun value_get_blob = lbug_value_get_blob(value : Pointer(Value), out_result : Pointer(Pointer(UInt8)), out_length : Pointer(UInt64)) : State
  fun value_get_uuid = lbug_value_get_uuid(value : Pointer(Value), out_result : Pointer(Pointer(UInt8))) : State
  fun value_to_string = lbug_value_to_string(value : Pointer(Value)) : Pointer(UInt8)

  fun node_val_get_id_val = lbug_node_val_get_id_val(node_val : Pointer(Value), out_value : Pointer(Value)) : State
  fun node_val_get_label_val = lbug_node_val_get_label_val(node_val : Pointer(Value), out_value : Pointer(Value)) : State
  fun node_val_get_property_size = lbug_node_val_get_property_size(node_val : Pointer(Value), out_value : Pointer(UInt64)) : State
  fun node_val_get_property_name_at = lbug_node_val_get_property_name_at(node_val : Pointer(Value), index : UInt64, out_result : Pointer(Pointer(UInt8))) : State
  fun node_val_get_property_value_at = lbug_node_val_get_property_value_at(node_val : Pointer(Value), index : UInt64, out_value : Pointer(Value)) : State

  fun rel_val_get_id_val = lbug_rel_val_get_id_val(rel_val : Pointer(Value), out_value : Pointer(Value)) : State
  fun rel_val_get_src_id_val = lbug_rel_val_get_src_id_val(rel_val : Pointer(Value), out_value : Pointer(Value)) : State
  fun rel_val_get_dst_id_val = lbug_rel_val_get_dst_id_val(rel_val : Pointer(Value), out_value : Pointer(Value)) : State
  fun rel_val_get_label_val = lbug_rel_val_get_label_val(rel_val : Pointer(Value), out_value : Pointer(Value)) : State
  fun rel_val_get_property_size = lbug_rel_val_get_property_size(rel_val : Pointer(Value), out_value : Pointer(UInt64)) : State
  fun rel_val_get_property_name_at = lbug_rel_val_get_property_name_at(rel_val : Pointer(Value), index : UInt64, out_result : Pointer(Pointer(UInt8))) : State
  fun rel_val_get_property_value_at = lbug_rel_val_get_property_value_at(rel_val : Pointer(Value), index : UInt64, out_value : Pointer(Value)) : State

  fun destroy_string = lbug_destroy_string(str : Pointer(UInt8)) : Void
  fun destroy_blob = lbug_destroy_blob(blob : Pointer(UInt8)) : Void

  fun query_summary_destroy = lbug_query_summary_destroy(query_summary : Pointer(QuerySummary)) : Void
  fun query_summary_get_compiling_time = lbug_query_summary_get_compiling_time(query_summary : Pointer(QuerySummary)) : Float64
  fun query_summary_get_execution_time = lbug_query_summary_get_execution_time(query_summary : Pointer(QuerySummary)) : Float64

  fun get_version = lbug_get_version : Pointer(UInt8)
  fun get_last_error = lbug_get_last_error : Pointer(UInt8)
end
