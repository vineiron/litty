#include "litty_smc.h"

#include <string.h>

#define LITTY_SMC_KERNEL_INDEX 2
#define LITTY_SMC_CMD_READ_BYTES 5
#define LITTY_SMC_CMD_WRITE_BYTES 6
#define LITTY_SMC_CMD_READ_INDEX 8
#define LITTY_SMC_CMD_READ_KEYINFO 9

typedef struct {
    char major;
    char minor;
    char build;
    char reserved[1];
    uint16_t release;
} smc_vers_t;

typedef struct {
    uint16_t version;
    uint16_t length;
    uint32_t cpu_p_limit;
    uint32_t gpu_p_limit;
    uint32_t mem_p_limit;
} smc_plimit_data_t;

typedef struct {
    uint32_t data_size;
    uint32_t data_type;
    char data_attributes;
} smc_key_info_raw_t;

typedef struct {
    uint32_t key;
    smc_vers_t vers;
    smc_plimit_data_t p_limit_data;
    smc_key_info_raw_t key_info;
    char result;
    char status;
    char data8;
    uint32_t data32;
    uint8_t bytes[32];
} smc_key_data_t;

static kern_return_t smc_call(
    io_connect_t conn,
    const smc_key_data_t *input,
    smc_key_data_t *output
) {
    size_t output_size = sizeof(*output);
    memset(output, 0, sizeof(*output));
    return IOConnectCallStructMethod(
        conn,
        LITTY_SMC_KERNEL_INDEX,
        input,
        sizeof(*input),
        output,
        &output_size
    );
}

kern_return_t litty_smc_open(litty_smc_t *out_smc) {
    if (!out_smc) {
        return kIOReturnBadArgument;
    }
    memset(out_smc, 0, sizeof(*out_smc));

    io_service_t service = IOServiceGetMatchingService(
        kIOMainPortDefault,
        IOServiceMatching("AppleSMC")
    );
    if (service == IO_OBJECT_NULL) {
        return kIOReturnNotFound;
    }

    io_connect_t conn = IO_OBJECT_NULL;
    kern_return_t kr = IOServiceOpen(service, mach_task_self(), 0, &conn);
    IOObjectRelease(service);
    if (kr != kIOReturnSuccess) {
        return kr;
    }

    out_smc->conn = conn;
    out_smc->is_open = true;
    return kIOReturnSuccess;
}

void litty_smc_close(litty_smc_t *smc) {
    if (!smc || !smc->is_open) {
        return;
    }
    IOServiceClose(smc->conn);
    smc->conn = IO_OBJECT_NULL;
    smc->is_open = false;
}

kern_return_t litty_smc_get_key_info(
    const litty_smc_t *smc,
    uint32_t key_fourcc,
    litty_smc_key_info_t *out_info
) {
    if (!smc || !smc->is_open || !out_info) {
        return kIOReturnBadArgument;
    }
    memset(out_info, 0, sizeof(*out_info));

    smc_key_data_t in_data;
    smc_key_data_t out_data;
    memset(&in_data, 0, sizeof(in_data));
    in_data.key = key_fourcc;
    in_data.data8 = LITTY_SMC_CMD_READ_KEYINFO;

    kern_return_t kr = smc_call(smc->conn, &in_data, &out_data);
    if (kr != kIOReturnSuccess) {
        return kr;
    }

    out_info->data_size = out_data.key_info.data_size;
    out_info->data_type = out_data.key_info.data_type;
    out_info->data_attributes = (uint8_t)out_data.key_info.data_attributes;
    out_info->smc_result = (uint8_t)out_data.result;
    return kIOReturnSuccess;
}

kern_return_t litty_smc_read_key(
    const litty_smc_t *smc,
    uint32_t key_fourcc,
    litty_smc_val_t *out_val
) {
    if (!smc || !smc->is_open || !out_val) {
        return kIOReturnBadArgument;
    }
    memset(out_val, 0, sizeof(*out_val));

    litty_smc_key_info_t info;
    kern_return_t kr = litty_smc_get_key_info(smc, key_fourcc, &info);
    if (kr != kIOReturnSuccess) {
        return kr;
    }
    if (info.smc_result != 0 || info.data_size == 0 || info.data_size > sizeof(out_val->bytes)) {
        return kIOReturnNotFound;
    }

    smc_key_data_t in_data;
    smc_key_data_t out_data;
    memset(&in_data, 0, sizeof(in_data));
    in_data.key = key_fourcc;
    in_data.key_info.data_size = info.data_size;
    in_data.data8 = LITTY_SMC_CMD_READ_BYTES;

    kr = smc_call(smc->conn, &in_data, &out_data);
    if (kr != kIOReturnSuccess) {
        return kr;
    }
    if (out_data.result != 0) {
        return kIOReturnError;
    }

    out_val->key = key_fourcc;
    out_val->data_size = info.data_size;
    out_val->data_type = info.data_type;
    out_val->data_attributes = info.data_attributes;
    memcpy(out_val->bytes, out_data.bytes, info.data_size);
    return kIOReturnSuccess;
}

kern_return_t litty_smc_write_key(
    const litty_smc_t *smc,
    uint32_t key_fourcc,
    const uint8_t *bytes,
    uint32_t data_size
) {
    if (!smc || !smc->is_open || !bytes || data_size == 0 || data_size > 32) {
        return kIOReturnBadArgument;
    }

    smc_key_data_t in_data;
    smc_key_data_t out_data;
    memset(&in_data, 0, sizeof(in_data));
    in_data.key = key_fourcc;
    in_data.key_info.data_size = data_size;
    in_data.data8 = LITTY_SMC_CMD_WRITE_BYTES;
    memcpy(in_data.bytes, bytes, data_size);

    kern_return_t kr = smc_call(smc->conn, &in_data, &out_data);
    if (kr != kIOReturnSuccess) {
        return kr;
    }
    return (out_data.result == 0) ? kIOReturnSuccess : kIOReturnError;
}

kern_return_t litty_smc_get_key_at_index(
    const litty_smc_t *smc,
    uint32_t index,
    uint32_t *out_fourcc
) {
    if (!smc || !smc->is_open || !out_fourcc) {
        return kIOReturnBadArgument;
    }

    smc_key_data_t in_data;
    smc_key_data_t out_data;
    memset(&in_data, 0, sizeof(in_data));
    in_data.data8 = LITTY_SMC_CMD_READ_INDEX;
    in_data.data32 = index;

    kern_return_t kr = smc_call(smc->conn, &in_data, &out_data);
    if (kr != kIOReturnSuccess) {
        return kr;
    }
    if (out_data.result != 0) {
        return kIOReturnNotFound;
    }

    *out_fourcc = out_data.key;
    return kIOReturnSuccess;
}
