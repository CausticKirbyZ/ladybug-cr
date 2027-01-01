module Ladybug
  # Identifies a node or relationship within the database.
  record InternalID, table_id : UInt64, offset : UInt64
end
