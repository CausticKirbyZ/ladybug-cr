module Ladybug
  # Renames a model field (`key`), skips it (`ignore`), or supplies a
  # `converter` with `.from_ladybug(value)` and `.to_ladybug(object)`.
  annotation Field
  end

  # Maps named columns and graph properties to typed instance variables.
  # Missing fields keep their initializers, or become nil when nullable.
  module Serializable
    macro included
      # Builds a model from the named columns of a result row.
      def self.from_row(row : ::Ladybug::Row) : self
        new(__ladybug_source: row)
      end

      # Builds a model from graph properties or a Cypher STRUCT.
      def self.from_properties(properties : ::Hash(::String, ::Ladybug::Value)) : self
        new(__ladybug_source: properties)
      end

      # :nodoc:
      def initialize(*, __ladybug_source source)
        {% verbatim do %}
          {% for ivar in @type.instance_vars %}
            {% ann = ivar.annotation(::Ladybug::Field) %}
            {% unless ann && ann[:ignore] %}
              {% key = (ann && ann[:key]) || ivar.name.stringify %}
              {% converter = ann && ann[:converter] %}
              if %value = ::Ladybug::Mapping.lookup(source, {{key}})
                @{{ivar.name}} = begin
                  {% if converter %}
                    {% if ivar.type.nilable? %}
                      %value.null? ? nil : {{converter}}.from_ladybug(%value)
                    {% else %}
                      {{converter}}.from_ladybug(%value)
                    {% end %}
                  {% else %}
                    ::Ladybug::Mapping.read(%value, {{ivar.type}})
                  {% end %}
                rescue %error : ::Exception
                  raise ::Ladybug::ConversionError.new("Cannot map #{{{@type.stringify}}}.#{{{key}}}: #{%error.message}", cause: %error)
                end
              {% unless ivar.has_default_value? || ivar.type.nilable? %}
              else
                raise ::Ladybug::ConversionError.new("Missing required field #{{{@type.stringify}}}.#{{{key}}}")
              {% end %}
              end
            {% end %}
          {% end %}
        {% end %}
      end
    end

    # Returns a parameter hash suitable for `Connection#execute` or a prepared statement.
    def to_params : Hash(String, Parameter)
      params = {} of String => Parameter
      {% for ivar in @type.instance_vars %}
        {% ann = ivar.annotation(::Ladybug::Field) %}
        {% unless ann && ann[:ignore] %}
          {% key = (ann && ann[:key]) || ivar.name.stringify %}
          {% converter = ann && ann[:converter] %}
          %field = @{{ivar.name}}
          {% if converter %}
            %encoded = begin
              %field.nil? ? nil : {{converter}}.to_ladybug(%field)
            rescue %error : ::Exception
              raise ::Ladybug::BindingError.new("Cannot encode #{{{@type.stringify}}}.#{{{key}}}: #{%error.message}", cause: %error)
            end
          {% else %}
            %encoded = %field
          {% end %}
          params[{{key}}] = ::Ladybug::Mapping.parameter(%encoded, {{key}})
        {% end %}
      {% end %}
      params
    end
  end

  # :nodoc:
  module Mapping
    extend self

    def lookup(source : Hash(String, Value), key : String) : Value?
      source[key]?
    end

    def lookup(source : Row, key : String) : Value?
      source.model_field?(key)
    end

    def read(value : Value, type : T.class) : T forall T
      {% if T == Value %}
        value
      {% elsif T.nilable? %}
        return nil if value.null?
        read_optional(value, type)
      {% elsif T <= Serializable %}
        value.to_model(type)
      {% elsif T <= Array && T != Value::Map %}
        read_array(value, type)
      {% elsif T <= Hash && T.type_vars[0] == String %}
        read_hash(value, type)
      {% else %}
        raw = value.raw
        return raw if raw.is_a?(T)
        raise ConversionError.new("Expected #{T}, got #{raw.class}")
      {% end %}
    end

    private def read_optional(value : Value, type : T?.class) : T forall T
      read(value, T)
    end

    private def read_array(value : Value, type : Array(T).class) : Array(T) forall T
      value.as_list.map { |element| read(element, T) }
    end

    private def read_hash(value : Value, type : Hash(String, T).class) : Hash(String, T) forall T
      value.as_struct.transform_values { |element| read(element, T) }
    end

    def parameter(field, key : String) : Parameter
      return field if field.is_a?(Parameter)
      raise BindingError.new("Cannot bind #{key} (#{field.class}). Specify a Ladybug::Field converter.")
    end
  end

  class Row
    # Maps this row without retaining the query result.
    def to_model(type : T.class) : T forall T
      type.from_row(self)
    end

    # :nodoc:
    def model_field?(key : String) : Value?
      if exact = self[key]?
        return exact
      end
      # Ladybug expands RETURN p.* into p.name, p.age, etc.
      suffix = ".#{key}"
      match = nil
      @names.each_with_index do |name, i|
        next unless name.ends_with?(suffix)
        raise ConversionError.new("Ambiguous column '#{key}'. Use a Cypher alias or Ladybug::Field(key: ...).") if match
        match = @values[i]
      end
      return match if match

      # A single RETURN p can supply the same fields as RETURN p.*.
      if size == 1
        case object = @values.first.raw
        when Node, Relationship, Hash(String, Value)
          return object[key]?
        end
      end
    end
  end

  struct Value
    # Maps the properties of a node, relationship, or STRUCT.
    def to_model(type : T.class) : T forall T
      case raw = @raw
      when Node, Relationship  then raw.to_model(type)
      when Hash(String, Value) then type.from_properties(raw)
      else
        raise ConversionError.new("Expected a node, relationship, or struct for #{T}, got #{raw.class}")
      end
    end
  end

  struct Node
    def to_model(type : T.class) : T forall T
      type.from_properties(properties)
    end
  end

  struct Relationship
    def to_model(type : T.class) : T forall T
      type.from_properties(properties)
    end
  end
end
