require "./spec_helper"

describe Ladybug::Value do
  it "preserves signed and unsigned integer widths, booleans, and floating-point widths" do
    row = Ladybug::Database.open do |db|
      db.connect do |conn|
        conn.query_one(<<-CYPHER)
          RETURN CAST(-128 AS INT8), CAST(-32768 AS INT16), CAST(-2147483648 AS INT32),
                 CAST('-9223372036854775808' AS INT64),
                 CAST('-18446744073709551617' AS INT128),
                 CAST(255 AS UINT8), CAST(65535 AS UINT16), CAST(4294967295 AS UINT32),
                 CAST('18446744073709551615' AS UINT64),
                 CAST(1.25 AS FLOAT), CAST(1.25 AS DOUBLE), false
          CYPHER
      end
    end

    row[0].as_i8.should eq(Int8::MIN)
    row[1].as_i16.should eq(Int16::MIN)
    row[2].as_i32.should eq(Int32::MIN)
    row[3].as_i64.should eq(Int64::MIN)
    row[4].as_i128.should eq(-18446744073709551617_i128)
    row[5].as_u8.should eq(UInt8::MAX)
    row[6].as_u16.should eq(UInt16::MAX)
    row[7].as_u32.should eq(UInt32::MAX)
    row[8].as_u64.should eq(UInt64::MAX)
    row[9].as_f32.should eq(1.25_f32)
    row[10].as_f64.should eq(1.25_f64)
    row[11].as_bool.should be_false
    row[11].as_bool?.should be_false
  end

  it "supports strict and nullable access to copied strings and NULL values" do
    row = Ladybug::Database.open do |db|
      db.connect do |conn|
        conn.query_one("RETURN 'Crème' AS text, CAST(NULL AS INT64) AS missing")
      end
    end

    row["text"].raw.should eq("Crème")
    row["text"].as_s_or_nil.should eq("Crème")
    row["text"].as_i64?.should be_nil
    expect_raises(Ladybug::ConversionError, /Int64/) { row["text"].as_i64_or_nil }
    row["missing"].null?.should be_true
    row["missing"].raw.should be_nil
    row["missing"].as_i64_or_nil.should be_nil
    expect_raises(Ladybug::ConversionError, /Nil/) { row["missing"].as_i64 }
  end

  it "copies dates, timestamp precisions, intervals, UUIDs, and binary blobs" do
    row = Ladybug::Database.open do |db|
      db.connect do |conn|
        conn.query_one(<<-'CYPHER')
          RETURN DATE('1969-12-31') AS date_value,
                 CAST('1969-12-31 23:59:59.999999' AS TIMESTAMP) AS timestamp_value,
                 CAST('2000-01-01 00:00:00.123456' AS TIMESTAMP_NS) AS nanos,
                 CAST('2000-01-01 00:00:00.123' AS TIMESTAMP_MS) AS millis,
                 CAST('2000-01-01 00:00:00' AS TIMESTAMP_SEC) AS seconds,
                 CAST('2000-01-01 01:00:00.1+01:00' AS TIMESTAMP_TZ) AS zoned,
                 INTERVAL('1 month 2 days 3 microseconds') AS span,
                 CAST('a0eebc99-9c0b-4ef8-bb6d-6bb9bd380a11' AS UUID) AS uuid_value,
                 BLOB('\\x00\\xFFa') AS payload, BLOB('') AS empty_blob
          CYPHER
      end
    end

    row["date_value"].as_time.should eq(Time.utc(1969, 12, 31))
    row["timestamp_value"].as_time.should eq(Time.unix_ns(-1000))
    row["nanos"].as_time.should eq(Time.utc(2000, 1, 1, nanosecond: 123_456_000))
    row["millis"].as_time.should eq(Time.utc(2000, 1, 1, nanosecond: 123_000_000))
    row["seconds"].as_time.should eq(Time.utc(2000, 1, 1))
    row["zoned"].as_time.should eq(Time.utc(2000, 1, 1, nanosecond: 100_000_000))
    row["zoned"].as_time.location.should eq(Time::Location::UTC)
    row["span"].as_interval.should eq(Ladybug::Interval.new(1, 2, 3_i64))
    row["uuid_value"].as_uuid.should eq(UUID.new("a0eebc99-9c0b-4ef8-bb6d-6bb9bd380a11"))
    row["payload"].as_bytes.should eq(Bytes[0x00, 0xFF, 0x61])
    row["empty_blob"].as_bytes.should be_empty
  end

  it "retains submicrosecond precision on a borrowed nanosecond timestamp" do
    handle = LibLbug.value_create_timestamp_ns(LibLbug::TimestampNs.new(value: -1_i64))
    begin
      timestamp = Ladybug::Converter.convert(handle)
    ensure
      LibLbug.value_destroy(handle)
    end

    timestamp.as_time.should eq(Time.utc(1969, 12, 31, 23, 59, 59, nanosecond: 999_999_999))
  end

  it "recursively copies lists, fixed arrays, structs, and ordered map entries" do
    row = Ladybug::Database.open do |db|
      db.connect do |conn|
        conn.query_one(<<-CYPHER)
          RETURN {point: {x: CAST(42 AS INT8)}, labels: ['a', NULL, 'b']} AS nested,
                 CAST([1, NULL, 3] AS INT16[3]) AS fixed,
                 map([42, 7], [['second'], NULL]) AS mapping,
                 CAST([] AS INT64[]) AS empty_list
          CYPHER
      end
    end

    nested = row["nested"].as_struct
    nested["point"].as_struct["x"].as_i8.should eq(42_i8)
    nested["labels"].as_list.map(&.as_s_or_nil).should eq(["a", nil, "b"])
    row["fixed"].as_list.map(&.as_i16_or_nil).should eq([1_i16, nil, 3_i16])
    mapping = row["mapping"].as_map
    mapping.map { |key, _| key.as_i64 }.should eq([42_i64, 7_i64])
    mapping[0][1].as_list[0].as_s.should eq("second")
    mapping[1][1].null?.should be_true
    row["empty_list"].as_list.should be_empty
  end

  it "reports unsupported types even when nested and can query again afterward" do
    Ladybug::Database.open do |db|
      db.connect do |conn|
        expect_raises(Ladybug::UnsupportedTypeError, /DECIMAL/) do
          conn.scalar("RETURN CAST('12.34' AS DECIMAL(4,2))")
        end
        expect_raises(Ladybug::UnsupportedTypeError, /UNION/) do
          conn.scalar("RETURN [union_value(score := 7)]")
        end
        conn.scalar("RETURN 42").as_i64.should eq(42_i64)
      end
    end
  end
end
