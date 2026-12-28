/* C interface of quietbox-ffi.
 *
 * Returned `char *` are owned by the caller: release them with qb_string_free.
 * "JSON" results are {"ok": ...} or {"error": "..."}. "Error" results are NULL on success,
 * otherwise a message in Turkish.
 */
#include <stddef.h>
#include <stdint.h>

typedef void (*qb_status_cb)(void *ctx, int32_t running, const char *message);
typedef void (*qb_event_cb)(void *ctx, const char *json);
typedef void (*qb_packet_cb)(void *ctx, const uint8_t *data, size_t len);
typedef struct qb_engine qb_engine;

void qb_string_free(char *s);

char *qb_config_load(const char *path);                                   /* JSON */
char *qb_config_save(const char *path, const char *config_json);          /* error */
/* Toggles a site, or the category at `category` if `domain` is NULL. */
char *qb_toggle(const char *path, uint32_t category, const char *domain); /* error */
/* The user's own sites; the built-in ones cannot be removed. */
char *qb_add_site(const char *path, const char *site);                    /* error */
char *qb_remove_site(const char *path, const char *domain);               /* error */

/* Blocks while measuring. */
char *qb_dns(const char *path, int32_t measure);                          /* JSON */
/* Blocks; finds and saves the best DNS server and strategy. */
char *qb_blockcheck(const char *path, qb_event_cb callback, void *ctx);   /* JSON */
void qb_blockcheck_cancel(void);

/* Connections opened from now on leave through this interface, so another app's VPN does not capture
 * them. NULL or 0 removes it. Start a running proxy again afterwards. */
void qb_set_interface(const char *name, uint32_t index);

/* SOCKS5 (TCP and UDP) and HTTP CONNECT on 127.0.0.1:port. */
char *qb_proxy_start(const char *path, uint16_t port, qb_status_cb callback, void *ctx); /* error */
void qb_proxy_stop(void);
/* The interface in use, then the latest UDP flows and TCP connections, one per line. */
char *qb_proxy_log(void);

/* Packet desync. qb_engine_new returns NULL unless the active profile uses --dpi-desync.
 * qb_engine_process returns 1 if the input packet must be dropped. */
qb_engine *qb_engine_new(const char *path);
int32_t qb_engine_process(qb_engine *engine, const uint8_t *packet, size_t len, qb_packet_cb emit, void *ctx);
void qb_engine_free(qb_engine *engine);
