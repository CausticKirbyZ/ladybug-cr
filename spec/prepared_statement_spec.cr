require "./spec_helper"

describe Ladybug::PreparedStatement do
  it "binds distinct native types from a named tuple" do
    Ladybug::Database.open do |database|
      database.connect do |connection|
        query = "RETURN $text AS text, $flag AS flag, $huge AS huge, $cost AS cost, " +
                "$data AS data, $moment AS moment, $missing AS missing"
        parameters = {
          text:    "O'Reilly",
          flag:    false,
          huge:    -1234567890123456789000_i128,
          cost:    1.25,
          data:    Bytes[0, 10, 255],
          moment:  Time.unix_ms(-1234),
          missing: nil,
        }
        connection.prepare(query) do |statement|
          statement.query(parameters) do |result|
            row = result.first
            row["text"].as_s.should eq(parameters[:text])
            row["flag"].as_bool.should eq(parameters[:flag])
            row["huge"].as_i128.should eq(parameters[:huge])
            row["cost"].as_f64.should eq(parameters[:cost])
            row["data"].as_bytes.should eq(parameters[:data])
            row["moment"].as_time.should eq(parameters[:moment])
            row["missing"].null?.should be_true
          end
        end
      end
    end
  end

  it "rebinds all supplied parameters and clears omitted values" do
    Ladybug::Database.open do |database|
      database.connect do |connection|
        connection.prepare("RETURN $a + $b") do |statement|
          statement.query({"a" => 2_i64, "b" => 3_i64}) { |result| result.first[0].as_i64.should eq(5) }
          statement.query({a: 4_i64, b: 5_i64}) { |result| result.first[0].as_i64.should eq(9) }
          expect_raises(Ladybug::QueryError, /Parameter a not found/) { statement.execute({"b" => 10_i64}) }
          statement.query({a: 8_i64, b: 9_i64}) { |result| result.first[0].as_i64.should eq(17) }
        end
      end
    end
  end

  it "reports preparation and binding errors and closes scoped statements" do
    Ladybug::Database.open do |database|
      database.connect do |connection|
        expect_raises(Ladybug::PreparationError, /Parser/) { connection.prepare("RETURN") }
        expect_raises(ArgumentError, /NUL/) { connection.prepare("RETURN 1\0 unexpected") }
        statement = connection.prepare("RETURN $value") do |prepared|
          expect_raises(Ladybug::BindingError, /Unsupported value/) { prepared.execute({value: [1]}) }
          expect_raises(Ladybug::BindingError, /String parameter name/) { prepared.execute({:value => 1}) }
          expect_raises(ArgumentError, /NUL/) { prepared.execute({"value\0suffix" => 1}) }
          expect_raises(ArgumentError, /NUL/) { prepared.execute({value: "text\0suffix"}) }
          prepared.execute({value: "valid"})
          prepared
        end

        statement.closed?.should be_true
        statement.close
        expect_raises(Ladybug::ClosedError) { statement.execute }
      end
    end
  end
end
