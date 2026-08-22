//  GUST — low-level Apple SMC access.
//  Reads are unprivileged; writes require root (that's what gustd is for).

#ifndef GUST_SMC_H
#define GUST_SMC_H

#include <stdint.h>

typedef struct {
    char     key[5];
    char     type[5];
    uint32_t size;
    uint8_t  bytes[32];
} gust_val;

/* 0 on success, non-zero kern_return_t / SMC result otherwise. */
int  gust_smc_open(void);
void gust_smc_close(void);

int  gust_smc_count(uint32_t *out_count);
int  gust_smc_key_at(uint32_t index, char out_key[5]);
int  gust_smc_read(const char *key, gust_val *out);
int  gust_smc_write(const char *key, const gust_val *in);

/* Type-aware conversion. decode returns NAN for unsupported types. */
float gust_decode(const gust_val *v);
int   gust_encode(gust_val *v, float value);

#endif
