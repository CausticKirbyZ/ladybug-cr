module Ladybug
  # A single-pass cursor. Each row is copied before advancing the native iterator.
  class Result
    include Native::Resource

    include Enumerable(Row)

    @closed = true
    @names : Array(String)?
    @types : Array(DataType)?

    # :nodoc:
    def initialize(@connection : Connection, @handle : LibLbug::QueryResult)
      begin
        check_success(pointerof(@handle))
        # Only the first result is exposed, but later statements can fail too.
        while LibLbug.query_result_has_next_query_result(pointerof(@handle))
          Native.check(LibLbug.query_result_get_next_query_result(pointerof(@handle), out following), QueryError)
          check_success(pointerof(following))
        end
        @connection.retain
        @closed = false
      rescue ex
        LibLbug.query_result_destroy(pointerof(@handle))
        raise ex
      end
    end

    private def check_success(result : LibLbug::QueryResult*) : Nil
      return if LibLbug.query_result_is_success(result)
      ptr = LibLbug.query_result_get_error_message(result)
      raise QueryError.new(ptr.null? ? "Query failed" : Native.string(ptr))
    end

    def closed? : Bool
      @closed
    end

    def close : Nil
      return if closed?
      @closed = true
      LibLbug.query_result_destroy(pointerof(@handle))
      @connection.release
    end

    # :nodoc:
    def finalize
      close
    end

    def column_count : Int32
      LibLbug.query_result_get_num_columns(handle).to_i
    end

    def row_count : UInt64
      LibLbug.query_result_get_num_tuples(handle)
    end

    def column_names : Array(String)
      names.dup
    end

    private def names : Array(String)
      ptr = handle
      @names ||= Array(String).new(column_count) do |i|
        Native.check(LibLbug.query_result_get_column_name(ptr, i.to_u64, out name), QueryError)
        Native.string(name)
      end
    end

    def column_types : Array(DataType)
      ptr = handle
      types = @types ||= Array(DataType).new(column_count) do |i|
        Native.check(LibLbug.query_result_get_column_data_type(ptr, i.to_u64, out type), QueryError)
        begin
          LibLbug.data_type_get_id(pointerof(type))
        ensure
          LibLbug.data_type_destroy(pointerof(type))
        end
      end
      types.dup
    end

    def compiling_time : Time::Span
      with_summary { |summary| LibLbug.query_summary_get_compiling_time(summary).milliseconds }
    end

    def execution_time : Time::Span
      with_summary { |summary| LibLbug.query_summary_get_execution_time(summary).milliseconds }
    end

    private def with_summary(&)
      Native.check(LibLbug.query_result_get_query_summary(handle, out summary), QueryError)
      begin
        yield pointerof(summary)
      ensure
        LibLbug.query_summary_destroy(pointerof(summary))
      end
    end

    def each(& : Row ->) : Nil
      columns = names
      while LibLbug.query_result_has_next(handle)
        yield read_row(columns)
      end
    end

    private def read_row(columns : Array(String)) : Row
      # Both tuple and values are borrowed from the result. Convert all columns
      # before yielding, as the next call to get_next reuses tuple storage.
      Native.check(LibLbug.query_result_get_next(handle, out tuple), QueryError)
      values = Array(Value).new(columns.size) do |i|
        Native.check(LibLbug.flat_tuple_get_value(pointerof(tuple), i.to_u64, out value), QueryError)
        Converter.convert(pointerof(value))
      end
      Row.new(columns, values)
    end

    private def handle : LibLbug::QueryResult*
      raise ClosedError.new("Result is closed") if closed?
      pointerof(@handle)
    end
  end
end
