#ifndef LITTY_POWER_H
#define LITTY_POWER_H

#include <stdbool.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    bool valid;
    bool battery_installed;
    bool external_connected;
    bool is_charging;
    int32_t current_capacity_pct;
    int32_t raw_max_capacity_mah;
    int32_t design_capacity_mah;
    int32_t cycle_count;
    int32_t design_cycle_count;
    int32_t voltage_mv;
    int64_t amperage_ma;           /* signed: negative = discharging, positive = charging */
    int32_t temperature_centi_c;   /* e.g. 3065 -> 30.65 C */
    int32_t system_load_mw;        /* from PowerTelemetryData.SystemLoad, 0 if unavailable */
} litty_battery_raw_t;

typedef struct {
    bool valid;
    bool clamshell_closed;
    bool sleep_disabled;
} litty_power_domain_raw_t;

bool litty_read_smart_battery(litty_battery_raw_t *out_battery);
bool litty_read_power_domain(litty_power_domain_raw_t *out_domain);

#ifdef __cplusplus
}
#endif

#endif /* LITTY_POWER_H */
