#pragma once
#include <stdbool.h>
#include <stdint.h>
#include <stddef.h>

typedef struct GBClient GBClient;
// Own one client per window model. A fixture requires an explicit test build.
// Zero selects Glassblade. Test-only profiles are password (1), SSO (2), OAuth (3).
GBClient *gb_open(uint8_t fixture);
// Commands copy borrowed UTF-8 before returning. False means not accepted.
bool gb_discover(const GBClient *, const char *server);
// One browser attempt at a time. Await the terminal event before retrying.
bool gb_sso(const GBClient *);
bool gb_oauth(const GBClient *);
bool gb_cancel_browser(const GBClient *);
bool gb_login(const GBClient *, const char *user, const char *password);
bool gb_select(const GBClient *, uint64_t epoch, uint64_t generation, const char *room);
bool gb_send(const GBClient *, uint64_t epoch, uint64_t generation, uint64_t request, const char *body);
// Copy the basename, caption and up to 24 MiB of file bytes before returning.
bool gb_send_attachment(const GBClient *, uint64_t epoch, uint64_t generation, uint64_t request,
                        const char *filename, const char *caption, const uint8_t *bytes, size_t len);
typedef struct GBPreview GBPreview;
// 0 success, 1 unavailable/cancelled, 2 size limit, 3 unsupported or corrupt.
typedef struct { const uint8_t *bytes; size_t len; uint8_t status; } GBImageData;
GBPreview *gb_preview_new(void);
// One blocking background read per handle. Bytes are borrowed until free.
GBImageData gb_preview_read(const GBClient *, const GBPreview *, uint64_t epoch,
                            uint64_t generation, const char *id, bool large);
// Cancel may race the read. Free once after both have returned.
void gb_preview_cancel(const GBPreview *);
void gb_preview_free(GBPreview *);
bool gb_favorite(const GBClient *, uint64_t epoch, uint64_t request, const char *room, bool value);
bool gb_security_refresh(const GBClient *, uint64_t epoch, uint64_t request);
bool gb_security_verify_self(const GBClient *, uint64_t epoch, uint64_t request);
bool gb_security_verify_device(const GBClient *, uint64_t epoch, uint64_t request, const char *device);
bool gb_security_accept(const GBClient *, uint64_t epoch, uint64_t request);
bool gb_security_confirm(const GBClient *, uint64_t epoch, uint64_t request);
bool gb_security_cancel(const GBClient *, uint64_t epoch, uint64_t request, bool mismatch);
bool gb_security_recover(const GBClient *, uint64_t epoch, uint64_t request, const char *key);
bool gb_security_setup_backup(const GBClient *, uint64_t epoch, uint64_t request);
bool gb_logout(const GBClient *, uint64_t epoch);
// One background reader. Free each owned JSON string once. NULL ends the stream.
char *gb_next(const GBClient *);
void gb_string_free(char *);
// Stop is idempotent and wakes the reader. Free once, after all calls have returned.
void gb_stop(const GBClient *);
void gb_free(GBClient *);
