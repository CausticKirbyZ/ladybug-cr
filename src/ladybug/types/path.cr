module Ladybug
  # The ordered nodes and relationships supplied by a path or recursive match.
  record Path, nodes : Array(Node), relationships : Array(Relationship)
end
