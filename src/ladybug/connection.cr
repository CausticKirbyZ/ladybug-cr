require "sync/mutex"

module Ladybug
  # A connection through which to query an open database.
  class Connection
    include Native::Resource

    @handle = LibLbug::Connection.new
    @mutex = Sync::Mutex.new
    @operation_mutex = Sync::Mutex.new
    @users = 0
    @transaction_owner : Fiber? = nil
    @transaction_failure : Exception? = nil

    def initialize(@database : Database)
      database_handle = @database.retain
      handle = LibLbug::Connection.new
      begin
        state = LibLbug.connection_init(pointerof(database_handle), pointerof(handle))
        Native.check(state, ConnectionError, "Could not open connection")
        @handle = handle
      rescue ex
        LibLbug.connection_destroy(pointerof(handle))
        @database.release
        raise ex
      end
    end

    def query(cypher : String, params : Hash | NamedTuple | Nil = nil) : Result
      unless params.nil?
        return prepare(cypher) { |statement| statement.query(params) }
      end
      query_native(cypher)
    end

    # Yields a result and closes it when the block exits.
    def query(cypher : String, params : Hash | NamedTuple | Nil = nil, &)
      result = query(cypher, params)
      begin
        yield result
      ensure
        result.close
      end
    end

    def execute(cypher : String, params : Hash | NamedTuple | Nil = nil) : Nil
      query(cypher, params).close
    end

    # Returns the first row. Raises `Enumerable::EmptyError` when there are no rows.
    def query_one(cypher : String, params : Hash | NamedTuple | Nil = nil) : Row
      query(cypher, params, &.first)
    end

    # Maps all rows to instances of the supplied model.
    def query_all(cypher : String, params : Hash | NamedTuple | Nil = nil, *, as type : T.class) : Array(T) forall T
      query(cypher, params) { |result| result.map { |row| row.to_model(type) } }
    end

    # Maps the first row, raising `Enumerable::EmptyError` for an empty result.
    def query_one(cypher : String, params : Hash | NamedTuple | Nil = nil, *, as type : T.class) : T forall T
      query_one(cypher, params).to_model(type)
    end

    # Returns the first column of the first row.
    def scalar(cypher : String, params : Hash | NamedTuple | Nil = nil) : Value
      query_one(cypher, params)[0]
    end

    def prepare(cypher : String) : PreparedStatement
      PreparedStatement.new(self, cypher)
    end

    # Yields a prepared statement and closes it when the block exits.
    def prepare(cypher : String, &)
      statement = prepare(cypher)
      begin
        yield statement
      ensure
        statement.close
      end
    end

    # Commits after the block returns and rolls back when it exits early or raises.
    def transaction(read_only : Bool = false, &)
      claim_transaction
      begin
        transaction_command(read_only ? "BEGIN TRANSACTION READ ONLY" : "BEGIN TRANSACTION")
        committed = false
        begin
          value = yield self
          transaction_command("COMMIT")
          committed = true
          value
        ensure
          unless committed
            begin
              transaction_command("ROLLBACK")
            rescue TransactionError
              # Ladybug can roll back a failed query itself. Preserve the original error.
            end
          end
        end
      ensure
        @mutex.synchronize do
          @transaction_owner = nil
          @transaction_failure = nil
        end
      end
    end

    # Sets the timeout, in milliseconds. Zero disables the timeout.
    def query_timeout=(milliseconds : Int) : Nil
      with_query_handle do |connection|
        state = LibLbug.connection_set_query_timeout(connection, milliseconds.to_u64)
        Native.check(state, ConnectionError, "Could not set query timeout")
      end
    end

    # Sets the timeout, rounding up to the nearest millisecond.
    def query_timeout=(timeout : Time::Span) : Nil
      raise ArgumentError.new("Query timeout must be nonnegative") if timeout < Time::Span.zero
      self.query_timeout = timeout.to_i.to_i128 * 1000 + (timeout.nanoseconds + 999_999) // 1_000_000
    end

    def interrupt : Nil
      with_handle { |connection| LibLbug.connection_interrupt(connection) }
    end

    def max_num_threads : UInt64
      with_query_handle do |connection|
        state = LibLbug.connection_get_max_num_thread_for_exec(connection, out count)
        Native.check(state, ConnectionError, "Could not get execution thread count")
        count
      end
    end

    # Sets the execution thread count. Zero restores the database's configured default.
    def max_num_threads=(count : Int) : Nil
      with_query_handle do |connection|
        state = LibLbug.connection_set_max_num_thread_for_exec(connection, count.to_u64)
        Native.check(state, ConnectionError, "Could not set execution thread count")
      end
    end

    def closed? : Bool
      @mutex.synchronize { @handle._connection.null? }
    end

    # Releases the connection. Close any open results and prepared statements first.
    def close : Nil
      handle = @mutex.synchronize do
        if @users == 0 && @transaction_owner.nil?
          current = @handle
          @handle = LibLbug::Connection.new
          current
        end
      end
      raise ConnectionError.new("Cannot close a connection with open results, statements, or active operations") unless handle
      destroy(handle)
    end

    # :nodoc:
    def finalize
      destroy(@handle)
    end

    # :nodoc:
    def retain : LibLbug::Connection
      handle = @mutex.synchronize do
        unless @handle._connection.null?
          @users += 1
          @handle
        end
      end
      handle || raise ClosedError.new("Connection is closed")
    end

    # :nodoc:
    def release : Nil
      @mutex.synchronize { @users -= 1 }
    end

    # :nodoc:
    def prepare_native(cypher : String) : LibLbug::PreparedStatement
      handle = LibLbug::PreparedStatement.new
      begin
        with_query_handle do |connection|
          state = LibLbug.connection_prepare(connection, Native.c_string(cypher), pointerof(handle))
          Native.check(state, PreparationError, "Could not prepare query")
          unless LibLbug.prepared_statement_is_success(pointerof(handle))
            error = LibLbug.prepared_statement_get_error_message(pointerof(handle))
            message = error.null? ? "Could not prepare query" : Native.string(error)
            raise PreparationError.new(message)
          end
        end
        handle
      rescue ex
        LibLbug.prepared_statement_destroy(pointerof(handle))
        abort_transaction(ex) if ex.is_a?(PreparationError)
        raise ex
      end
    end

    # :nodoc:
    def execute_native(statement : LibLbug::PreparedStatement) : Result
      run_query { |connection, result| LibLbug.connection_execute(connection, pointerof(statement), result) }
    end

    private def query_native(cypher : String, *, allow_aborted : Bool = false) : Result
      run_query(allow_aborted: allow_aborted) do |connection, result|
        LibLbug.connection_query(connection, Native.c_string(cypher), result)
      end
    end

    private def run_query(*, allow_aborted : Bool = false, & : LibLbug::Connection*, LibLbug::QueryResult* -> LibLbug::State) : Result
      with_query_handle(allow_aborted: allow_aborted) do |connection|
        result = LibLbug::QueryResult.new
        state = yield connection, pointerof(result)
        unless state.success?
          begin
            message = Native.last_error
            if message.nil? && !result._query_result.null?
              error = LibLbug.query_result_get_error_message(pointerof(result))
              message = Native.string(error) unless error.null?
            end
            raise QueryError.new(message || "Could not execute query")
          ensure
            LibLbug.query_result_destroy(pointerof(result))
          end
        end
        Result.new(self, result)
      end
    rescue ex : QueryError
      abort_transaction(ex)
      raise ex
    end

    private def with_handle(&)
      handle = retain
      begin
        yield pointerof(handle)
      ensure
        release
      end
    end

    private def with_query_handle(*, allow_aborted : Bool = false, &)
      @operation_mutex.synchronize do
        with_handle do |handle|
          owner, failure = @mutex.synchronize { {@transaction_owner, @transaction_failure} }
          if owner && owner != Fiber.current
            raise TransactionError.new("Connection is in a transaction on another fiber")
          end
          if failure && !allow_aborted
            raise TransactionError.new("Transaction is aborted", cause: failure)
          end
          yield handle
        end
      end
    end

    private def claim_transaction : Nil
      @operation_mutex.synchronize do
        status = @mutex.synchronize do
          if @handle._connection.null?
            :closed
          elsif @transaction_owner
            :active
          else
            @transaction_owner = Fiber.current
            :claimed
          end
        end
        case status
        when :closed
          raise ClosedError.new("Connection is closed")
        when :active
          raise TransactionError.new("Connection already has an active transaction")
        end
      end
    end

    private def transaction_command(cypher : String) : Nil
      query_native(cypher, allow_aborted: cypher == "ROLLBACK").close
    rescue ex : QueryError
      raise TransactionError.new(ex.message, cause: ex)
    end

    private def abort_transaction(error : Exception) : Nil
      # The engine can roll back an active transaction on error. Block further
      # queries in this scope so they cannot run as automatic transactions.
      @mutex.synchronize do
        @transaction_failure ||= error if @transaction_owner == Fiber.current
      end
    end

    private def destroy(handle : LibLbug::Connection) : Nil
      unless handle._connection.null?
        LibLbug.connection_destroy(pointerof(handle))
        @database.release
      end
    end
  end
end
