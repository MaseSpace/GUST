#include "include/smc.h"
#include <string.h>
#include <math.h>
#include <IOKit/IOKitLib.h>

#define SMC_CMD_READ_BYTES   5
#define SMC_CMD_WRITE_BYTES  6
#define SMC_CMD_READ_INDEX   8
#define SMC_CMD_READ_KEYINFO 9
#define KERNEL_INDEX_SMC     2

typedef struct { uint8_t major, minor, build, reserved[1]; uint16_t release; } SMCVersion;
typedef struct { uint16_t version, length; uint32_t cpuPLimit, gpuPLimit, memPLimit; } SMCPLimit;
typedef struct { uint32_t dataSize; uint32_t dataType; uint8_t dataAttributes; } SMCKeyInfo;

typedef struct {
    uint32_t   key;
    SMCVersion vers;
    SMCPLimit  pLimit;
    SMCKeyInfo keyInfo;
    uint8_t    result;
    uint8_t    status;
    uint8_t    data8;
    uint32_t   data32;
    uint8_t    bytes[32];
} SMCParam;

static io_connect_t g_conn = 0;

static uint32_t str_to_key(const char *s) {
    return ((uint32_t)(uint8_t)s[0] << 24) | ((uint32_t)(uint8_t)s[1] << 16) |
           ((uint32_t)(uint8_t)s[2] <<  8) |  (uint32_t)(uint8_t)s[3];
}
static void key_to_str(uint32_t k, char *o) {
    o[0] = (k >> 24) & 0xff; o[1] = (k >> 16) & 0xff;
    o[2] = (k >>  8) & 0xff; o[3] =  k        & 0xff; o[4] = 0;
}

static int smc_call(SMCParam *in, SMCParam *out) {
    size_t osize = sizeof(SMCParam);
    kern_return_t r = IOConnectCallStructMethod(g_conn, KERNEL_INDEX_SMC,
                                               in, sizeof(SMCParam), out, &osize);
    if (r != KERN_SUCCESS) return (int)r;
    if (out->result != 0)  return 0x1000 | out->result;
    return 0;
}

int gust_smc_open(void) {
    if (g_conn) return 0;
    io_service_t svc = IOServiceGetMatchingService(kIOMainPortDefault,
                                                  IOServiceMatching("AppleSMC"));
    if (!svc) return -1;
    kern_return_t r = IOServiceOpen(svc, mach_task_self(), 0, &g_conn);
    IOObjectRelease(svc);
    if (r != KERN_SUCCESS) { g_conn = 0; return (int)r; }
    return 0;
}

void gust_smc_close(void) {
    if (g_conn) { IOServiceClose(g_conn); g_conn = 0; }
}

int gust_smc_count(uint32_t *out_count) {
    gust_val v;
    int r = gust_smc_read("#KEY", &v);
    if (r) return r;
    *out_count = (uint32_t)gust_decode(&v);
    return 0;
}

int gust_smc_key_at(uint32_t index, char out_key[5]) {
    SMCParam in, out;
    memset(&in, 0, sizeof in); memset(&out, 0, sizeof out);
    in.data8  = SMC_CMD_READ_INDEX;
    in.data32 = index;
    int r = smc_call(&in, &out);
    if (r) return r;
    key_to_str(out.key, out_key);
    return 0;
}

int gust_smc_read(const char *key, gust_val *out) {
    SMCParam in, res;
    memset(out, 0, sizeof *out);

    memset(&in, 0, sizeof in); memset(&res, 0, sizeof res);
    in.key   = str_to_key(key);
    in.data8 = SMC_CMD_READ_KEYINFO;
    int r = smc_call(&in, &res);
    if (r) return r;

    uint32_t size = res.keyInfo.dataSize;
    if (size > 32) size = 32;
    memcpy(out->key, key, 4); out->key[4] = 0;
    key_to_str(res.keyInfo.dataType, out->type);
    out->size = size;

    memset(&in, 0, sizeof in); memset(&res, 0, sizeof res);
    in.key = str_to_key(key);
    in.keyInfo.dataSize = size;
    in.data8 = SMC_CMD_READ_BYTES;
    r = smc_call(&in, &res);
    if (r) return r;

    memcpy(out->bytes, res.bytes, 32);
    return 0;
}

int gust_smc_write(const char *key, const gust_val *val) {
    SMCParam in, res;
    memset(&in, 0, sizeof in); memset(&res, 0, sizeof res);
    in.key = str_to_key(key);
    in.keyInfo.dataSize = val->size;
    in.data8 = SMC_CMD_WRITE_BYTES;
    memcpy(in.bytes, val->bytes, 32);
    return smc_call(&in, &res);
}

float gust_decode(const gust_val *v) {
    const uint8_t *b = v->bytes;
    if (!strcmp(v->type, "flt ")) { float f; memcpy(&f, b, 4); return f; }
    if (!strcmp(v->type, "ui8 ")) return (float)b[0];
    if (!strcmp(v->type, "si8 ")) return (float)(int8_t)b[0];
    if (!strcmp(v->type, "ui16")) return (float)(((uint16_t)b[0] << 8) | b[1]);
    if (!strcmp(v->type, "ui32"))
        return (float)(((uint32_t)b[0] << 24) | ((uint32_t)b[1] << 16) |
                       ((uint32_t)b[2] <<  8) |  (uint32_t)b[3]);
    if (!strcmp(v->type, "fpe2")) return (float)((((uint16_t)b[0] << 8) | b[1]) >> 2);
    if (!strcmp(v->type, "fp88")) return (float)(((uint16_t)b[0] << 8) | b[1]) / 256.0f;
    if (!strcmp(v->type, "sp78")) return (float)(int16_t)(((uint16_t)b[0] << 8) | b[1]) / 256.0f;
    if (!strcmp(v->type, "flag")) return b[0] ? 1.0f : 0.0f;
    return NAN;
}

int gust_encode(gust_val *v, float value) {
    uint8_t *b = v->bytes;
    memset(b, 0, 32);
    if (!strcmp(v->type, "flt ")) { memcpy(b, &value, 4); v->size = 4; return 0; }
    if (!strcmp(v->type, "ui8 ") || !strcmp(v->type, "flag")) {
        if (value < 0) value = 0; if (value > 255) value = 255;
        b[0] = (uint8_t)value; v->size = 1; return 0;
    }
    if (!strcmp(v->type, "ui16")) {
        uint16_t x = (uint16_t)value;
        b[0] = x >> 8; b[1] = x & 0xff; v->size = 2; return 0;
    }
    if (!strcmp(v->type, "fpe2")) {
        uint16_t x = (uint16_t)(value * 4.0f);
        b[0] = x >> 8; b[1] = x & 0xff; v->size = 2; return 0;
    }
    if (!strcmp(v->type, "fp88")) {
        uint16_t x = (uint16_t)(value * 256.0f);
        b[0] = x >> 8; b[1] = x & 0xff; v->size = 2; return 0;
    }
    return -1;
}
