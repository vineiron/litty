#ifndef LITTY_POWER_H
#define LITTY_POWER_H

#include <stdbool.h>
#include <stdint.h>
#include <dispatch/dispatch.h>
#include <IOKit/IOKitLib.h>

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
    int64_t amperage_ma;
    int32_t temperature_centi_c;
    int32_t system_load_mw;
} litty_battery_raw_t;

typedef struct {
    bool valid;
    bool clamshell_closed;
    bool sleep_disabled;
} litty_power_domain_raw_t;

typedef enum {
    LITTY_POWER_EVENT_WILL_SLEEP = 1,
    LITTY_POWER_EVENT_HAS_POWERED_ON = 2,
} litty_power_event_t;

typedef void (*litty_power_event_callback_t)(litty_power_event_t event, void *context);

typedef struct {
    io_connect_t root_port;
    IONotificationPortRef notify_port;
    io_object_t notifier;
    litty_power_event_callback_t callback;
    void *context;
    bool is_started;
} litty_power_monitor_t;

bool litty_read_smart_battery(litty_battery_raw_t *out_battery);
bool litty_read_power_domain(litty_power_domain_raw_t *out_domain);
bool litty_power_monitor_start(
    litty_power_monitor_t *monitor,
    dispatch_queue_t queue,
    litty_power_event_callback_t callback,
    void *context
);
void litty_power_monitor_stop(litty_power_monitor_t *monitor);

#ifdef __cplusplus
}
#endif

#endif
