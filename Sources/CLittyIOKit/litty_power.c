#include "litty_power.h"

#include <string.h>
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>

static bool dict_get_bool(CFDictionaryRef dict, CFStringRef key, bool *out_val) {
    CFTypeRef val = CFDictionaryGetValue(dict, key);
    if (!val || CFGetTypeID(val) != CFBooleanGetTypeID()) {
        return false;
    }
    *out_val = CFBooleanGetValue((CFBooleanRef)val);
    return true;
}

static bool dict_get_i64(CFDictionaryRef dict, CFStringRef key, int64_t *out_val) {
    CFTypeRef val = CFDictionaryGetValue(dict, key);
    if (!val || CFGetTypeID(val) != CFNumberGetTypeID()) {
        return false;
    }
    int64_t tmp = 0;
    if (!CFNumberGetValue((CFNumberRef)val, kCFNumberSInt64Type, &tmp)) {
        return false;
    }
    *out_val = tmp;
    return true;
}

static int32_t dict_get_i32_or(CFDictionaryRef dict, CFStringRef key, int32_t fallback) {
    int64_t v = 0;
    return dict_get_i64(dict, key, &v) ? (int32_t)v : fallback;
}

bool litty_read_smart_battery(litty_battery_raw_t *out_battery) {
    if (!out_battery) {
        return false;
    }
    memset(out_battery, 0, sizeof(*out_battery));

    io_service_t service = IOServiceGetMatchingService(
        kIOMainPortDefault,
        IOServiceMatching("AppleSmartBattery")
    );
    if (service == IO_OBJECT_NULL) {
        return false;
    }

    CFMutableDictionaryRef props = NULL;
    kern_return_t kr = IORegistryEntryCreateCFProperties(service, &props, kCFAllocatorDefault, 0);
    IOObjectRelease(service);
    if (kr != kIOReturnSuccess || !props) {
        return false;
    }

    out_battery->valid = true;
    (void)dict_get_bool(props, CFSTR("BatteryInstalled"), &out_battery->battery_installed);
    (void)dict_get_bool(props, CFSTR("ExternalConnected"), &out_battery->external_connected);
    (void)dict_get_bool(props, CFSTR("IsCharging"), &out_battery->is_charging);

    int32_t cur_cap = dict_get_i32_or(props, CFSTR("CurrentCapacity"), 0);
    int32_t max_cap = dict_get_i32_or(props, CFSTR("MaxCapacity"), 100);
    if (max_cap > 0 && max_cap != 100) {
        int64_t pct = ((int64_t)cur_cap * 100 + (max_cap / 2)) / max_cap;
        if (pct < 0) pct = 0;
        if (pct > 100) pct = 100;
        out_battery->current_capacity_pct = (int32_t)pct;
    } else {
        out_battery->current_capacity_pct = cur_cap;
    }
    out_battery->raw_max_capacity_mah = dict_get_i32_or(props, CFSTR("AppleRawMaxCapacity"), 0);
    out_battery->design_capacity_mah = dict_get_i32_or(props, CFSTR("DesignCapacity"), 0);
    out_battery->cycle_count = dict_get_i32_or(props, CFSTR("CycleCount"), 0);
    out_battery->design_cycle_count = dict_get_i32_or(props, CFSTR("DesignCycleCount9C"), 1000);
    out_battery->voltage_mv = dict_get_i32_or(props, CFSTR("Voltage"), 0);
    out_battery->temperature_centi_c = dict_get_i32_or(props, CFSTR("Temperature"), 0);

    int64_t amp = 0;
    if (dict_get_i64(props, CFSTR("InstantAmperage"), &amp) ||
        dict_get_i64(props, CFSTR("Amperage"), &amp)) {
        out_battery->amperage_ma = amp;
    }

    CFTypeRef telemetry = CFDictionaryGetValue(props, CFSTR("PowerTelemetryData"));
    if (telemetry && CFGetTypeID(telemetry) == CFDictionaryGetTypeID()) {
        out_battery->system_load_mw = dict_get_i32_or(
            (CFDictionaryRef)telemetry,
            CFSTR("SystemLoad"),
            0
        );
    }

    CFRelease(props);
    return true;
}

bool litty_read_power_domain(litty_power_domain_raw_t *out_domain) {
    if (!out_domain) {
        return false;
    }
    memset(out_domain, 0, sizeof(*out_domain));

    io_service_t service = IOServiceGetMatchingService(
        kIOMainPortDefault,
        IOServiceMatching("IOPMrootDomain")
    );
    if (service == IO_OBJECT_NULL) {
        return false;
    }

    CFTypeRef lid_prop = IORegistryEntryCreateCFProperty(
        service,
        CFSTR("AppleClamshellState"),
        kCFAllocatorDefault,
        0
    );
    if (lid_prop) {
        if (CFGetTypeID(lid_prop) == CFBooleanGetTypeID()) {
            out_domain->clamshell_closed = CFBooleanGetValue((CFBooleanRef)lid_prop);
        }
        CFRelease(lid_prop);
    }

    CFTypeRef sleep_prop = IORegistryEntryCreateCFProperty(
        service,
        CFSTR("SleepDisabled"),
        kCFAllocatorDefault,
        0
    );
    if (sleep_prop) {
        if (CFGetTypeID(sleep_prop) == CFBooleanGetTypeID()) {
            out_domain->sleep_disabled = CFBooleanGetValue((CFBooleanRef)sleep_prop);
        }
        CFRelease(sleep_prop);
    }

    IOObjectRelease(service);
    out_domain->valid = true;
    return true;
}
