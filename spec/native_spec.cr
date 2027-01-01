require "./spec_helper"

describe "LibLbug ABI" do
  it "reports the linked Ladybug library version" do
    Ladybug.library_version.should_not be_empty
  end

  it "matches the C ABI layouts and enum values" do
    source = File.join(__DIR__, "abi.c")
    output = IO::Memory.new
    probe = File.tempfile("ladybug-cr-abi-", nil)
    begin
      probe.close
      Process.run("cc", [source, "-o", probe.path], error: STDERR).success?.should be_true
      Process.run(probe.path, output: output).success?.should be_true
    ensure
      File.delete?(probe.path)
    end

    native = {} of String => Int64
    output.to_s.each_line do |line|
      key, value = line.strip.split('=', 2)
      native[key] = value.to_i64
    end
    crystal = {
      "sizeof.lbug_system_config"                                 => sizeof(LibLbug::SystemConfig),
      "offsetof.lbug_system_config.buffer_pool_size"              => offsetof(LibLbug::SystemConfig, @buffer_pool_size),
      "offsetof.lbug_system_config.enable_compression"            => offsetof(LibLbug::SystemConfig, @enable_compression),
      "offsetof.lbug_system_config.max_db_size"                   => offsetof(LibLbug::SystemConfig, @max_db_size),
      "offsetof.lbug_system_config.physical_plan_pool_per_thread" => offsetof(LibLbug::SystemConfig, @physical_plan_pool_per_thread),
      "sizeof.lbug_database"                                      => sizeof(LibLbug::Database),
      "sizeof.lbug_connection"                                    => sizeof(LibLbug::Connection),
      "sizeof.lbug_prepared_statement"                            => sizeof(LibLbug::PreparedStatement),
      "offsetof.lbug_prepared_statement._bound_values"            => offsetof(LibLbug::PreparedStatement, @_bound_values),
      "sizeof.lbug_query_result"                                  => sizeof(LibLbug::QueryResult),
      "offsetof.lbug_query_result._is_owned_by_cpp"               => offsetof(LibLbug::QueryResult, @_is_owned_by_cpp),
      "sizeof.lbug_flat_tuple"                                    => sizeof(LibLbug::FlatTuple),
      "sizeof.lbug_logical_type"                                  => sizeof(LibLbug::LogicalType),
      "sizeof.lbug_value"                                         => sizeof(LibLbug::Value),
      "offsetof.lbug_value._is_owned_by_cpp"                      => offsetof(LibLbug::Value, @_is_owned_by_cpp),
      "sizeof.lbug_internal_id_t"                                 => sizeof(LibLbug::InternalId),
      "offsetof.lbug_internal_id_t.offset"                        => offsetof(LibLbug::InternalId, @offset),
      "sizeof.lbug_date_t"                                        => sizeof(LibLbug::Date),
      "sizeof.lbug_timestamp_ns_t"                                => sizeof(LibLbug::TimestampNs),
      "sizeof.lbug_timestamp_ms_t"                                => sizeof(LibLbug::TimestampMs),
      "sizeof.lbug_timestamp_sec_t"                               => sizeof(LibLbug::TimestampSec),
      "sizeof.lbug_timestamp_tz_t"                                => sizeof(LibLbug::TimestampTz),
      "sizeof.lbug_timestamp_t"                                   => sizeof(LibLbug::Timestamp),
      "sizeof.lbug_interval_t"                                    => sizeof(LibLbug::Interval),
      "offsetof.lbug_interval_t.micros"                           => offsetof(LibLbug::Interval, @micros),
      "sizeof.lbug_query_summary"                                 => sizeof(LibLbug::QuerySummary),
      "sizeof.lbug_int128_t"                                      => sizeof(LibLbug::Int128),
      "offsetof.lbug_int128_t.high"                               => offsetof(LibLbug::Int128, @high),
      "enum.lbug_state.LbugSuccess"                               => LibLbug::State::Success.value,
      "enum.lbug_state.LbugError"                                 => LibLbug::State::Error.value,
      "enum.lbug_data_type_id.LBUG_INT64"                         => LibLbug::DataTypeId::Int64.value,
      "enum.lbug_data_type_id.LBUG_INT128"                        => LibLbug::DataTypeId::Int128.value,
      "enum.lbug_data_type_id.LBUG_TIMESTAMP_NS"                  => LibLbug::DataTypeId::TimestampNs.value,
      "enum.lbug_data_type_id.LBUG_BLOB"                          => LibLbug::DataTypeId::Blob.value,
    }
    native.should eq(crystal.transform_values(&.to_i64))
  end
end
