# ladybug-cr

Use [Ladybug](https://github.com/LadybugDB/ladybug) as an embedded graph database from Crystal. Run Cypher queries, bind parameters, and read nodes, relationships, and paths as Crystal values. No database server is required.

## Installation

Install Ladybug 0.24.1 with its shared library on the system that builds and runs your application. On Arch Linux, the `ladybug-bin` package provides both the linker name `liblbug.so` and the runtime library `liblbug.so.0`. If your distribution splits out development files, install the development package on the build machine too.

The shard uses Crystal's `@[Link("lbug")]` and the standard system library paths. It does not download native code, build Ladybug, or invoke the `lbug` CLI. Applications need only the shard's Crystal sources and the installed library.

These bindings are tested with Crystal 1.22.3 and Ladybug 0.24.1 on Linux x86-64. The C API passes configuration structs by value, so other engine versions may be binary incompatible.

Add the shard to your application's `shard.yml` and run `shards install`.

```yaml
dependencies:
  ladybug-cr:
    github: CausticKirbyZ/ladybug-cr
    branch: main
```

## First query

```crystal
require "ladybug-cr"

Ladybug::Database.open do |db|
  db.connect do |conn|
    conn.execute("CREATE NODE TABLE Person(name STRING PRIMARY KEY, age INT64)")
    conn.execute("CREATE (:Person {name: $name, age: $age})", {name: "Alice", age: 30_i64})

    conn.query("MATCH (p:Person) WHERE p.age >= $min RETURN p", {min: 21_i64}) do |result|
      result.each do |row|
        person = row["p"].as_node
        puts person["name"].as_s # Alice
      end
    end
  end
end
```

`Database.open` defaults to `:memory:`. Pass a file path to create or reopen a persistent database. Use `Ladybug::Config` to override engine defaults, for example when reopening an existing file for reading.

```crystal
config = Ladybug::Config.new(read_only: true, max_num_threads: 2)
Ladybug::Database.open("people.lbug", config) do |db|
  db.connect do |conn|
    puts conn.scalar("MATCH (p:Person) RETURN count(p)").as_i64
  end
end
```

## Queries and results

| Method | Return value |
| --- | --- |
| `execute` | Discards the result and returns `nil` |
| `query` | A single-pass `Ladybug::Result` or the block's value |
| `query_one` | First row or, with `as: Person`, a model. Raises `Enumerable::EmptyError` if empty |
| `query_all(..., as: Person)` | An `Array(Person)`, empty if there are no matches |
| `scalar` | First column of the first row as a `Ladybug::Value` |
| `prepare` | Reusable statement or the block's value |

Use one Cypher statement per call. For a batch, only the first result is accessible. Errors in later results still raise. Use a transaction for atomic writes.

Results expose `column_names`, `column_types`, `column_count`, `row_count`, `compiling_time`, and `execution_time`. Timings are Crystal `Time::Span` values. Access a row by name or zero-based index. A missing column raises, while `row["missing"]?` returns `nil`. A present column containing a database null returns a `Value` with `null?` true. Rows are copied into Crystal memory and remain usable after their result closes.

### Values

Accessors check the exact type. For a nullable string, `as_s_or_nil` accepts a string or null and raises on other types. Use `as_s?` when any other type should also return `nil`. Use `raw` for the underlying Crystal value.

| Ladybug type | Crystal accessor and value |
| --- | --- |
| STRING, BOOL, BLOB | `as_s`, `as_bool`, `as_bytes` |
| Signed and unsigned integers | `as_i8` through `as_i128`, `as_u8` through `as_u64` |
| FLOAT, DOUBLE | `as_f32`, `as_f64` |
| DATE, TIMESTAMP variants | `as_time` gives a UTC `Time` |
| UUID, INTERVAL | `as_uuid`, `as_interval` with months, days, and microseconds |
| LIST, ARRAY | `as_list` gives an array of values |
| STRUCT, MAP | `as_struct` gives a string-keyed hash, `as_map` gives ordered key-value pairs |
| NODE, REL, RECURSIVE_REL | `as_node`, `as_relationship`, `as_path` |
| INTERNAL_ID | `as_internal_id` with table ID and offset |

Nodes and relationships expose `id`, `label`, and `properties`. Use `[]` and `[]?` for property access. Relationships also carry `src_id` and `dst_id`. A path exposes `nodes` and `relationships`. See [the graph example](examples/graph.cr).

Decimal and union results raise `Ladybug::UnsupportedTypeError`. Cast them in Cypher to a supported type if needed. The C API uses NUL-terminated strings. Use BLOB for binary data containing zero bytes.

## Mapping rows to Crystal models

Include `Ladybug::Serializable` in a class or struct. Crystal generates the mapping at compile time. The following example uses the `Person` table from the first query.

```crystal
class Person
  include Ladybug::Serializable

  property name : String
  property age : Int64
  property email : String?

  @[Ladybug::Field(ignore: true)]
  property cached : Bool = false
end

people = conn.query_all("MATCH (p:Person) RETURN p.*", as: Person)
person = conn.query_one("MATCH (p:Person {name: $name}) RETURN p", {name: "Alice"}, as: Person)
puts person.age
```

The same `as:` helpers work on prepared statements. To map one row at a time, use `row.to_model(Person)` or `Person.from_row(row)` inside a query block. For graph values, use `row["p"].as_node.to_model(Person)` or `row["p"].to_model(Person)`.

- Exact names take priority. A unique qualified column such as `p.age` also matches `age`. If both `a.age` and `b.age` are present, alias one in Cypher or specify `@[Ladybug::Field(key: "a.age")]`.
- Extra columns are ignored. A missing field keeps its default or becomes `nil` if nullable. A returned NULL overrides a nullable default. Missing required fields, ambiguous names, and type mismatches raise `Ladybug::ConversionError`.
- Use the Crystal type matching the database width, such as `Int64` for INT64. Nested models can read nodes, relationships and STRUCT values. Lists can map to `Array(Person)` or other typed arrays.
- A single node, relationship or STRUCT can supply the model's properties directly. For a query returning multiple objects, match each column to a nested model field.

### Writing parameters and converting fields

`person.to_params` returns a string-keyed hash for `execute`, `query`, and prepared statements. Keys follow `Ladybug::Field(key: ...)` in both directions. Ignored fields are skipped and should have a default or nullable type. Supply a converter for a field whose Crystal representation differs from its database value.

```crystal
module ScoreConverter
  def self.from_ladybug(value : Ladybug::Value) : Int32
    value.as_s.to_i
  end

  def self.to_ladybug(score : Int32) : String
    score.to_s
  end
end

struct Score
  include Ladybug::Serializable

  @[Ladybug::Field(key: "points", converter: ScoreConverter)]
  getter value : Int32
end

score = conn.query_one("RETURN '17' AS points", as: Score)
conn.scalar("RETURN $points", score.to_params).as_s # => "17"
```

Nullable fields pass nil through without calling the converter. Parameters must be supported scalar inputs. For nested objects and collections, use a converter that returns a supported type or bind the nested model's own `to_params` separately. See the [runnable example](examples/serialization.cr) for inserts and reads.

## Prepared statements and transactions

Pass a named tuple or a string-keyed hash. Omit the `$` prefix from parameter names. Supported inputs include `nil`, booleans, integers up to the signed 128-bit range, floating-point numbers, strings, `Bytes`, and `Time` (microsecond precision). Supply every parameter on every execution. Use bound parameters for data and keep Cypher syntax in the query string.

```crystal
conn.transaction do |tx|
  tx.prepare("CREATE (:Person {name: $name, age: $age})") do |insert|
    insert.execute({name: "Ben", age: 24_i64})
    insert.execute({name: "Sam", age: 36_i64})
  end
end
```

The block commits on normal completion and rolls back on exceptions or early exit. When a native query or preparation fails, the transaction is marked aborted even if the block rescues the error. Rescue outside the transaction to retry. Nested transactions raise `Ladybug::TransactionError`. Rescue `Ladybug::Error` for shard errors or a specific subclass such as `Ladybug::QueryError`.

## Resource management

Block forms close resources even when a block raises. For explicit ownership use `Database.new`, `db.connect`, `conn.prepare`, and `conn.query` without blocks. Close results and statements before their connection, then close the database. Repeated `close` is safe. A parent with open children refuses to close.

Native calls block the calling thread. Use a separate connection per concurrent workload and keep each result and statement on one fiber. Set `conn.query_timeout = 5.seconds` or `conn.max_num_threads = 2` to limit a query's resources. Call `conn.interrupt` from another thread to request cancellation.

## Development

Run these commands from the shard root. The test suite uses a C compiler and the system header `<lbug.h>` to verify that the Crystal bindings match the installed C API. This check runs only during development.

```sh
crystal tool format --check src spec examples
crystal spec
crystal docs
crystal run examples/serialization.cr
crystal run examples/graph.cr
```

The basic and transaction examples create tables in `test.db` in their working directory. Run them in fresh directories to keep existing databases untouched.

```sh
root="$PWD"
for example in basic transactions; do
  (cd "$(mktemp -d)" && crystal run "$root/examples/$example.cr")
done
```

The specs use real in-memory and temporary file databases. No upstream source checkout is required. `Ladybug.library_version` reports the loaded engine version.

## License

[MIT](LICENSE)
