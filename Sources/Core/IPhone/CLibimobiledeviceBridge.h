#ifndef MO_CLIBIMOBILEDEVICE_BRIDGE_H
#define MO_CLIBIMOBILEDEVICE_BRIDGE_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// USB device hot-plug event callback (1 = ADD, 2 = REMOVE, 3 = PAIRED).
typedef void (*mo_ios_device_event_cb)(int event_type, const char *udid, void *context);

/// Opaque single-session installation_proxy handle for fast chunked queries without repeated TLS handshakes.
typedef struct mo_ios_instproxy_session mo_ios_instproxy_session_t;

/// Frees any string returned by mo_ios_* functions.
void mo_ios_free_string(char *str);

/// Subscribes to USB-only usbmuxd add/remove/paired events. Returns 0 on success.
int mo_ios_subscribe_events(mo_ios_device_event_cb callback, void *context);

/// Unsubscribes active usbmuxd event listener.
void mo_ios_unsubscribe_events(void);

/// Returns newline-separated USB-connected iOS device UDIDs (empty string if none). Caller must free.
char *mo_ios_list_usb_udids(void);

/// Fast single-handshake lockdown summary (global device info + targeted non-blocking disk_usage keys
/// + battery + backup). Never triggers blocking CalculateDiskUsage.
char *mo_ios_lockdown_get_summary_xml(const char *udid, int *out_err_code);

/// Queries lockdown domain/key and returns XML plist string. Sets out_err_code to lockdownd_error_t (0 = success).
char *mo_ios_lockdown_get_xml(const char *udid, const char *domain, const char *key, int *out_err_code);

/// Queries diagnostics_relay IORegistry entry by name and/or class and returns XML plist string.
char *mo_ios_diagnostics_ioreg_xml(const char *udid, const char *entry_name, const char *entry_class, int *out_err_code);

/// Lists apps (metadata without disk usage calculation) for application_type ("User" or "System").
char *mo_ios_instproxy_list_apps_xml(const char *udid, const char *application_type, int show_placeholders, int *out_err_code);

/// Opens a reusable installation_proxy session for fast multi-chunk disk usage queries.
mo_ios_instproxy_session_t *mo_ios_instproxy_open(const char *udid, int *out_err_code);

/// Queries StaticDiskUsage & DynamicDiskUsage for a batch of bundle IDs over an existing session.
char *mo_ios_instproxy_session_lookup_sizes_xml(
    mo_ios_instproxy_session_t *session,
    const char * const *bundle_ids,
    int count,
    int show_placeholders,
    int *out_err_code
);

/// Closes and frees an installation_proxy session.
void mo_ios_instproxy_close(mo_ios_instproxy_session_t *session);

/// Calculates StaticDiskUsage & DynamicDiskUsage for a small batch of bundle IDs (one-shot).
char *mo_ios_instproxy_lookup_sizes_xml(const char *udid, const char * const *bundle_ids, int count, int show_placeholders, int *out_err_code);

/// Uninstalls an application (active or offloaded placeholder) by bundle ID. Returns 0 on success.
int mo_ios_instproxy_uninstall(const char *udid, const char *bundle_id);

/// Queries AFC device info (Model, FSTotalBytes, FSFreeBytes, FSBlockSize) as XML plist string.
char *mo_ios_afc_device_info_xml(const char *udid, int *out_err_code);

/// Computes bounded recursive directory size on com.apple.afc. Returns bytes (>= 0) or -1 on error.
int64_t mo_ios_afc_dir_size(const char *udid, const char *path, int max_depth, int *out_file_count);

/// Scans com.apple.crashreportcopymobile, counts total files/bytes, and copies key diagnostic logs
/// (Analytics, Jetsam, DiskWrites, CPUResource, Panics, App crashes) to local_dest_dir.
/// Returns newline-separated remote paths found.
char *mo_ios_crashlogs_collect(
    const char *udid,
    const char *local_dest_dir,
    int64_t *out_total_bytes,
    int *out_total_count,
    int *out_err_code
);

/// Removes crash and diagnostic log files under com.apple.crashreportcopymobile. Returns 0 on success.
int mo_ios_crashlogs_clear(const char *udid, int *out_removed_count, int64_t *out_removed_bytes);

/// Lists top-level files/directories and their sizes under /Documents via house_arrest (VendDocuments).
char *mo_ios_house_arrest_list_docs_xml(const char *udid, const char *bundle_id, int *out_err_code);

/// Exports a single file from house_arrest /Documents to local_dest_path on Mac. Returns 0 on success.
int mo_ios_house_arrest_export_file(const char *udid, const char *bundle_id, const char *remote_path, const char *local_dest_path);

/// Removes a file or directory under /Documents via house_arrest (VendDocuments). Returns 0 on success.
int mo_ios_house_arrest_remove_path(const char *udid, const char *bundle_id, const char *remote_path);

/// Lists installed provisioning profiles via misagent as XML plist array of metadata dictionaries.
char *mo_ios_misagent_list_profiles_xml(const char *udid, int *out_err_code);

/// Removes a provisioning profile by UUID via misagent. Returns 0 on success.
int mo_ios_misagent_remove_profile(const char *udid, const char *profile_uuid);

#ifdef __cplusplus
}
#endif

#endif /* MO_CLIBIMOBILEDEVICE_BRIDGE_H */
