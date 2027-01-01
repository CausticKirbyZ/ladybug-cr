require "set"
require "sync/mutex"

module Ladybug
  # Scalar input types accepted by prepared statements.
  alias Parameter = Nil | Bool | Number::Primitive | String | Bytes | Time

  # A query that can be executed repeatedly with different named parameters.
  class PreparedStatement
    include Native::Resource

    @handle = LibLbug::PreparedStatement.new
    @mutex = Sync::Mutex.new
    @previous_names : Set(String)? = nil

    # :nodoc:
    def initialize(@connection : Connection, @cypher : String)
      @connection.retain
      begin
        @handle = @connection.prepare_native(@cypher)
      rescue ex
        @connection.release
        raise ex
      end
    end

    def query(params : Hash | NamedTuple | Nil = nil) : Result
      @mutex.synchronize do
        raise ClosedError.new("Prepared statement is closed") if @handle._prepared_statement.null?
        parameters = normalize_parameters(params)
        names = parameters.keys.to_set
        if (previous = @previous_names) && previous != names
          # The C API retains bound values between executions and cannot clear them.
          replacement = @connection.prepare_native(@cypher)
          LibLbug.prepared_statement_destroy(pointerof(@handle))
          @handle = replacement
        end
        @previous_names = names
        parameters.each { |name, value| bind(name, value) }
        @connection.execute_native(@handle)
      end
    end

    # Yields a result and closes it when the block exits.
    def query(params : Hash | NamedTuple | Nil = nil, &)
      result = query(params)
      begin
        yield result
      ensure
        result.close
      end
    end

    # Maps all rows from this execution. An empty result returns an empty array.
    def query_all(params : Hash | NamedTuple | Nil = nil, *, as type : T.class) : Array(T) forall T
      query(params) { |result| result.map { |row| row.to_model(type) } }
    end

    # Maps the first row, raising `Enumerable::EmptyError` for an empty result.
    def query_one(params : Hash | NamedTuple | Nil = nil, *, as type : T.class) : T forall T
      query(params) { |result| result.first.to_model(type) }
    end

    def execute(params : Hash | NamedTuple | Nil = nil) : Nil
      query(params).close
    end

    def closed? : Bool
      @mutex.synchronize { @handle._prepared_statement.null? }
    end

    def close : Nil
      handle = @mutex.synchronize do
        current = @handle
        @handle = LibLbug::PreparedStatement.new
        current
      end
      destroy(handle)
    end

    # :nodoc:
    def finalize
      destroy(@handle)
    end

    private def normalize_parameters(params : Hash | NamedTuple | Nil) : Hash(String, Parameter)
      parameters = {} of String => Parameter
      if params
        params.each do |key, value|
          unless key.is_a?(String) || params.is_a?(NamedTuple)
            raise BindingError.new("Expected a String parameter name, got #{key.class}")
          end
          name = Native.c_string(key.to_s)
          unless value.is_a?(Parameter)
            raise BindingError.new("Unsupported value for parameter #{name}: #{value.class}")
          end
          parameters[name] = value
        end
      end
      parameters
    end

    private def bind(name : String, value : Parameter) : Nil
      statement = pointerof(@handle)
      state = case value
              when Nil
                bind_owned_value(name, LibLbug.value_create_null)
              when Bytes
                bind_owned_value(name, LibLbug.value_create_blob(value, value.size.to_u64))
              when Time
                micros = value.to_unix * 1_000_000 + value.nanosecond // 1_000
                LibLbug.prepared_statement_bind_timestamp(statement, name, LibLbug::Timestamp.new(value: micros))
              when Int128, UInt128
                if value.is_a?(UInt128) && value > Int128::MAX.to_u128
                  raise BindingError.new("Parameter #{name} exceeds Ladybug's INT128 range")
                end
                number = value.to_i128
                native = LibLbug::Int128.new(low: number.to_u64!, high: (number >> 64).to_i64)
                bind_owned_value(name, LibLbug.value_create_int128(native))
              when String
                LibLbug.prepared_statement_bind_string(statement, name, Native.c_string(value))
              when Bool
                LibLbug.prepared_statement_bind_bool(statement, name, value)
              when Int8
                LibLbug.prepared_statement_bind_int8(statement, name, value)
              when Int16
                LibLbug.prepared_statement_bind_int16(statement, name, value)
              when Int32
                LibLbug.prepared_statement_bind_int32(statement, name, value)
              when Int64
                LibLbug.prepared_statement_bind_int64(statement, name, value)
              when UInt8
                LibLbug.prepared_statement_bind_uint8(statement, name, value)
              when UInt16
                LibLbug.prepared_statement_bind_uint16(statement, name, value)
              when UInt32
                LibLbug.prepared_statement_bind_uint32(statement, name, value)
              when UInt64
                LibLbug.prepared_statement_bind_uint64(statement, name, value)
              when Float32
                LibLbug.prepared_statement_bind_float(statement, name, value)
              when Float64
                LibLbug.prepared_statement_bind_double(statement, name, value)
              else
                raise BindingError.new("Unsupported value for parameter #{name}: #{value.class}")
              end
      Native.check(state, BindingError, "Could not bind parameter #{name}")
    end

    private def bind_owned_value(name : String, value : LibLbug::Value*) : LibLbug::State
      if value.null?
        raise BindingError.new(Native.last_error || "Could not create native value for parameter #{name}")
      end
      begin
        LibLbug.prepared_statement_bind_value(pointerof(@handle), name, value)
      ensure
        LibLbug.value_destroy(value)
      end
    end

    private def destroy(handle : LibLbug::PreparedStatement) : Nil
      unless handle._prepared_statement.null?
        LibLbug.prepared_statement_destroy(pointerof(handle))
        @connection.release
      end
    end
  end
end
