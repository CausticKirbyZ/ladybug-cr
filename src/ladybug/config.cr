module Ladybug
  # Options used when opening a database. Omitted options use Ladybug's native defaults.
  struct Config
    def initialize(*,
                   buffer_pool_size : Int::Primitive? = nil,
                   max_num_threads : Int::Primitive? = nil,
                   enable_compression : Bool? = nil,
                   read_only : Bool? = nil,
                   max_db_size : Int::Primitive? = nil,
                   auto_checkpoint : Bool? = nil,
                   checkpoint_threshold : Int::Primitive? = nil,
                   throw_on_wal_replay_failure : Bool? = nil,
                   enable_checksums : Bool? = nil,
                   enable_multi_writes : Bool? = nil,
                   enable_default_hash_index : Bool? = nil,
                   physical_plan_pool_per_thread : Int::Primitive? = nil)
      @native = LibLbug.default_system_config
      @native.buffer_pool_size = buffer_pool_size.to_u64 unless buffer_pool_size.nil?
      @native.max_num_threads = max_num_threads.to_u64 unless max_num_threads.nil?
      @native.enable_compression = enable_compression unless enable_compression.nil?
      @native.read_only = read_only unless read_only.nil?
      @native.max_db_size = max_db_size.to_u64 unless max_db_size.nil?
      @native.auto_checkpoint = auto_checkpoint unless auto_checkpoint.nil?
      @native.checkpoint_threshold = checkpoint_threshold.to_u64 unless checkpoint_threshold.nil?
      @native.throw_on_wal_replay_failure = throw_on_wal_replay_failure unless throw_on_wal_replay_failure.nil?
      @native.enable_checksums = enable_checksums unless enable_checksums.nil?
      @native.enable_multi_writes = enable_multi_writes unless enable_multi_writes.nil?
      @native.enable_default_hash_index = enable_default_hash_index unless enable_default_hash_index.nil?
      @native.physical_plan_pool_per_thread = physical_plan_pool_per_thread.to_u64 unless physical_plan_pool_per_thread.nil?
    end

    delegate buffer_pool_size, max_num_threads, enable_compression, read_only, max_db_size,
      auto_checkpoint, checkpoint_threshold, throw_on_wal_replay_failure, enable_checksums,
      enable_multi_writes, enable_default_hash_index, physical_plan_pool_per_thread, to: @native

    # :nodoc:
    def to_native : LibLbug::SystemConfig
      @native
    end
  end
end
