require "sync/mutex"

module Ladybug
  # An open Ladybug database. Pass a filesystem path to persist data.
  class Database
    include Native::Resource

    @handle = LibLbug::Database.new
    @mutex = Sync::Mutex.new
    @connections = 0

    def initialize(path : String = ":memory:", config : Config = Config.new)
      handle = LibLbug::Database.new
      begin
        state = LibLbug.database_init(Native.c_string(path), config.to_native, pointerof(handle))
        Native.check(state, DatabaseError, "Could not open database")
        @handle = handle
      rescue ex
        LibLbug.database_destroy(pointerof(handle))
        raise ex
      end
    end

    # Opens a database for the duration of the block and returns the block's value.
    def self.open(path : String = ":memory:", config : Config = Config.new, &)
      database = new(path, config)
      begin
        yield database
      ensure
        database.close
      end
    end

    def connect : Connection
      Connection.new(self)
    end

    # Opens a connection for the duration of the block and returns the block's value.
    def connect(&)
      connection = connect
      begin
        yield connection
      ensure
        connection.close
      end
    end

    def closed? : Bool
      @mutex.synchronize { @handle._database.null? }
    end

    # Releases the database handle. All connections must be closed first.
    def close : Nil
      handle = @mutex.synchronize do
        if @connections == 0
          current = @handle
          @handle = LibLbug::Database.new
          current
        end
      end || raise DatabaseError.new("Cannot close a database with open connections")
      LibLbug.database_destroy(pointerof(handle)) unless handle._database.null?
    end

    # :nodoc:
    def finalize
      LibLbug.database_destroy(pointerof(@handle)) unless @handle._database.null?
    end

    # :nodoc:
    def retain : LibLbug::Database
      handle = @mutex.synchronize do
        unless @handle._database.null?
          @connections += 1
          @handle
        end
      end
      handle || raise ClosedError.new("Database is closed")
    end

    # :nodoc:
    def release : Nil
      @mutex.synchronize { @connections -= 1 }
    end
  end
end
