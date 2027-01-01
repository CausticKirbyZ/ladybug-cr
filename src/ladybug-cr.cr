require "./ladybug/lib_lbug"
require "./ladybug/native"
require "./ladybug/value"
require "./ladybug/row"
require "./ladybug/**"

# Embedded Ladybug graph databases. Start with `Database.open`.
module Ladybug
  VERSION = "0.1.0"

  # Logical column type reported by a query result.
  alias DataType = LibLbug::DataTypeId

  # Version reported by the dynamically linked database engine.
  def self.library_version : String
    Native.string(LibLbug.get_version)
  end
end
