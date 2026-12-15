#ifndef LITTY_SMC_H
#define LITTY_SMC_H

#include <stdbool.h>
#include <stdint.h>
#include <IOKit/IOKitLib.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    io_connect_t conn;
    bool is_open;
} litty_smc_t;

typedef struct {
    uint32_t data_size;
    uint32_t data_type;
    uint8_t data_attributes;
    uint8_t smc_result;
} litty_smc_key_info_t;

typedef struct {
    uint32_t key;
    uint32_t data_size;
    uint32_t data_type;
    uint8_t data_attributes;
    uint8_t bytes[32];
} litty_smc_val_t;

kern_return_t litty_smc_open(litty_smc_t *out_smc);
void litty_smc_close(litty_smc_t *smc);

kern_return_t litty_smc_get_key_info(
    const litty_smc_t *smc,
    uint32_t key_fourcc,
    litty_smc_key_info_t *out_info
);

kern_return_t litty_smc_read_key(
    const litty_smc_t *smc,
    uint32_t key_fourcc,
    litty_smc_val_t *out_val
);

kern_return_t litty_smc_write_key(
    const litty_smc_t *smc,
    uint32_t key_fourcc,
    const uint8_t *bytes,
    uint32_t data_size
);

kern_return_t litty_smc_get_key_at_index(
    const litty_smc_t *smc,
    uint32_t index,
    uint32_t *out_fourcc
);

#ifdef __cplusplus
}
#endif

#endif /* LITTY_SMC_H */
