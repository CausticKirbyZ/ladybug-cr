module Ladybug
  # Base class for database and shard errors.
  class Error < Exception
  end

  class DatabaseError < Error
  end

  class ConnectionError < Error
  end

  class QueryError < Error
  end

  class PreparationError < Error
  end

  class BindingError < Error
  end

  class TransactionError < Error
  end

  class ConversionError < Error
  end

  class UnsupportedTypeError < ConversionError
  end

  class ClosedError < Error
  end
end
