module Ladybug
  # :nodoc:
  module Native
    extend self

    # Reference#dup copies pointers and registers a second finalizer.
    module Resource
      def dup : NoReturn
        raise Error.new("Cannot duplicate a native #{self.class} handle")
      end
    end

    # The C API returns caller-owned strings, including diagnostic messages.
    def string(ptr : UInt8*) : String
      raise Error.new(last_error || "Ladybug returned a null string") if ptr.null?
      begin
        String.new(ptr)
      ensure
        LibLbug.destroy_string(ptr)
      end
    end

    # This consumes the thread-local diagnostic. Read it before any cleanup calls.
    def last_error : String?
      ptr = LibLbug.get_last_error
      string(ptr) unless ptr.null?
    end

    def check(state : LibLbug::State, error : Error.class = Error, context : String = "Ladybug operation failed") : Nil
      unless state == LibLbug::State::Success
        raise error.new(last_error || context)
      end
    end

    def c_string(value : String) : String
      raise ArgumentError.new("Ladybug C strings cannot contain NUL") if value.includes?('\0')
      value
    end
  end
end
