#include <stddef.h>
#include <stdio.h>
#include <lbug.h>

#define SIZE(T) printf("sizeof.%s=%zu\n", #T, sizeof(T))
#define OFF(T, F) printf("offsetof.%s.%s=%zu\n", #T, #F, offsetof(T, F))
#define ENUM(E, V) printf("enum.%s.%s=%d\n", #E, #V, (int)(V))

int main(void) {
    SIZE(lbug_system_config);
    OFF(lbug_system_config, buffer_pool_size);
    OFF(lbug_system_config, enable_compression);
    OFF(lbug_system_config, max_db_size);
    OFF(lbug_system_config, physical_plan_pool_per_thread);
    SIZE(lbug_database);
    SIZE(lbug_connection);
    SIZE(lbug_prepared_statement);
    OFF(lbug_prepared_statement, _bound_values);
    SIZE(lbug_query_result);
    OFF(lbug_query_result, _is_owned_by_cpp);
    SIZE(lbug_flat_tuple);
    SIZE(lbug_logical_type);
    SIZE(lbug_value);
    OFF(lbug_value, _is_owned_by_cpp);
    SIZE(lbug_internal_id_t);
    OFF(lbug_internal_id_t, offset);
    SIZE(lbug_date_t);
    SIZE(lbug_timestamp_ns_t);
    SIZE(lbug_timestamp_ms_t);
    SIZE(lbug_timestamp_sec_t);
    SIZE(lbug_timestamp_tz_t);
    SIZE(lbug_timestamp_t);
    SIZE(lbug_interval_t);
    OFF(lbug_interval_t, micros);
    SIZE(lbug_query_summary);
    SIZE(lbug_int128_t);
    OFF(lbug_int128_t, high);
    ENUM(lbug_state, LbugSuccess);
    ENUM(lbug_state, LbugError);
    ENUM(lbug_data_type_id, LBUG_INT64);
    ENUM(lbug_data_type_id, LBUG_INT128);
    ENUM(lbug_data_type_id, LBUG_TIMESTAMP_NS);
    ENUM(lbug_data_type_id, LBUG_BLOB);
    return 0;
}
