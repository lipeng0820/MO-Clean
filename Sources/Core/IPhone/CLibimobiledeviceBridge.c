#include "CLibimobiledeviceBridge.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <pthread.h>
#include <sys/stat.h>

#include <plist/plist.h>
#include <libimobiledevice/libimobiledevice.h>
#include <libimobiledevice/lockdown.h>
#include <libimobiledevice/diagnostics_relay.h>
#include <libimobiledevice/installation_proxy.h>
#include <libimobiledevice/afc.h>
#include <libimobiledevice/house_arrest.h>
#include <libimobiledevice/misagent.h>

static const char *MO_CLIENT_LABEL = "MO-Clean";

struct mo_ios_instproxy_session {
    idevice_t dev;
    instproxy_client_t ipc;
};

// MARK: - Helpers

void mo_ios_free_string(char *str) {
    if (str != NULL) {
        free(str);
    }
}

static char *plist_to_malloc_xml(plist_t node) {
    if (!node) return NULL;
    char *xml = NULL;
    uint32_t len = 0;
    if (plist_to_xml(node, &xml, &len) != PLIST_ERR_SUCCESS || !xml) {
        return NULL;
    }
    char *copy = (char *)malloc((size_t)len + 1);
    if (copy) {
        memcpy(copy, xml, len);
        copy[len] = '\0';
    }
    plist_mem_free(xml);
    return copy;
}

static int open_usb_device(const char *udid, idevice_t *out_dev) {
    if (!out_dev) return IDEVICE_E_INVALID_ARG;
    *out_dev = NULL;
    const char *target = (udid && udid[0] != '\0') ? udid : NULL;
    return (int)idevice_new_with_options(out_dev, target, IDEVICE_LOOKUP_USBMUX);
}

// MARK: - Event Subscription

static pthread_mutex_t g_event_mutex = PTHREAD_MUTEX_INITIALIZER;
static idevice_subscription_context_t g_event_ctx = NULL;
static mo_ios_device_event_cb g_event_cb = NULL;
static void *g_event_user_data = NULL;

static void internal_event_trampoline(const idevice_event_t *event, void *user_data) {
    (void)user_data;
    if (!event) return;
    if (event->conn_type != CONNECTION_USBMUXD) return;

    mo_ios_device_event_cb cb = NULL;
    void *ctx = NULL;
    pthread_mutex_lock(&g_event_mutex);
    cb = g_event_cb;
    ctx = g_event_user_data;
    pthread_mutex_unlock(&g_event_mutex);

    if (cb && event->udid) {
        cb((int)event->event, event->udid, ctx);
    }
}

int mo_ios_subscribe_events(mo_ios_device_event_cb callback, void *context) {
    idevice_subscription_context_t old_ctx = NULL;
    pthread_mutex_lock(&g_event_mutex);
    old_ctx = g_event_ctx;
    g_event_ctx = NULL;
    g_event_cb = callback;
    g_event_user_data = context;
    pthread_mutex_unlock(&g_event_mutex);

    if (old_ctx != NULL) {
        idevice_events_unsubscribe(old_ctx);
    }

    idevice_subscription_context_t new_ctx = NULL;
    idevice_error_t err = idevice_events_subscribe(&new_ctx, internal_event_trampoline, NULL);

    pthread_mutex_lock(&g_event_mutex);
    if (err == IDEVICE_E_SUCCESS) {
        g_event_ctx = new_ctx;
    } else {
        g_event_cb = NULL;
        g_event_user_data = NULL;
        g_event_ctx = NULL;
    }
    pthread_mutex_unlock(&g_event_mutex);
    return (int)err;
}

void mo_ios_unsubscribe_events(void) {
    idevice_subscription_context_t old_ctx = NULL;
    pthread_mutex_lock(&g_event_mutex);
    old_ctx = g_event_ctx;
    g_event_ctx = NULL;
    g_event_cb = NULL;
    g_event_user_data = NULL;
    pthread_mutex_unlock(&g_event_mutex);

    if (old_ctx != NULL) {
        idevice_events_unsubscribe(old_ctx);
    }
}

char *mo_ios_list_usb_udids(void) {
    idevice_info_t *list = NULL;
    int count = 0;
    if (idevice_get_device_list_extended(&list, &count) != IDEVICE_E_SUCCESS || !list || count <= 0) {
        if (list) idevice_device_list_extended_free(list);
        return strdup("");
    }

    size_t cap = 256;
    size_t used = 0;
    char *buf = (char *)malloc(cap);
    if (!buf) {
        idevice_device_list_extended_free(list);
        return NULL;
    }
    buf[0] = '\0';

    for (int i = 0; i < count; i++) {
        if (!list[i] || list[i]->conn_type != CONNECTION_USBMUXD || !list[i]->udid) {
            continue;
        }
        const char *u = list[i]->udid;
        if (strstr(buf, u) != NULL) continue;
        size_t ulen = strlen(u);
        if (used + ulen + 2 >= cap) {
            cap = (used + ulen + 2) * 2;
            char *nbuf = (char *)realloc(buf, cap);
            if (!nbuf) break;
            buf = nbuf;
        }
        if (used > 0) {
            buf[used++] = '\n';
        }
        memcpy(buf + used, u, ulen);
        used += ulen;
        buf[used] = '\0';
    }

    idevice_device_list_extended_free(list);
    return buf;
}

// MARK: - Lockdown (Fast Single-Session Targeted Summary)

static void copy_lockdown_keys(lockdownd_client_t lckd, const char *domain, const char **keys, int count, plist_t dest) {
    for (int i = 0; i < count; i++) {
        plist_t val = NULL;
        if (lockdownd_get_value(lckd, domain, keys[i], &val) == LOCKDOWN_E_SUCCESS && val) {
            plist_dict_set_item(dest, keys[i], val);
        }
    }
}

char *mo_ios_lockdown_get_summary_xml(const char *udid, int *out_err_code) {
    if (out_err_code) *out_err_code = 0;
    idevice_t dev = NULL;
    int derr = open_usb_device(udid, &dev);
    if (derr != IDEVICE_E_SUCCESS || !dev) {
        if (out_err_code) *out_err_code = derr;
        return NULL;
    }

    lockdownd_client_t lckd = NULL;
    lockdownd_error_t lerr = lockdownd_client_new_with_handshake(dev, &lckd, MO_CLIENT_LABEL);
    if (lerr != LOCKDOWN_E_SUCCESS || !lckd) {
        if (out_err_code) *out_err_code = (int)lerr;
        idevice_free(dev);
        return NULL;
    }

    plist_t root = plist_new_dict();

    plist_t global_d = plist_new_dict();
    const char *global_keys[] = { "DeviceName", "ProductType", "ProductVersion", "BuildVersion", "PasswordProtected" };
    copy_lockdown_keys(lckd, NULL, global_keys, 5, global_d);
    plist_dict_set_item(root, "global", global_d);

    // Query ONLY non-blocking individual keys in com.apple.disk_usage
    // (querying the whole domain triggers a 60s blocking CalculateDiskUsage walk on iOS!)
    plist_t disk_d = plist_new_dict();
    const char *disk_keys[] = {
        "TotalDiskCapacity", "TotalSystemCapacity", "TotalDataCapacity",
        "AmountDataAvailable", "AmountDataReserved", "AmountRestoreAvailable"
    };
    copy_lockdown_keys(lckd, "com.apple.disk_usage", disk_keys, 6, disk_d);
    plist_dict_set_item(root, "disk", disk_d);

    plist_t batt_d = plist_new_dict();
    const char *batt_keys[] = { "BatteryCurrentCapacity", "BatteryIsCharging" };
    copy_lockdown_keys(lckd, "com.apple.mobile.battery", batt_keys, 2, batt_d);
    plist_dict_set_item(root, "battery", batt_d);

    plist_t backup_d = plist_new_dict();
    const char *backup_keys[] = { "CloudBackupEnabled", "WillEncrypt", "LastCloudBackupDate", "LastiTunesBackupDate" };
    copy_lockdown_keys(lckd, "com.apple.mobile.backup", backup_keys, 4, backup_d);
    plist_dict_set_item(root, "backup", backup_d);

    char *xml = plist_to_malloc_xml(root);
    plist_free(root);
    lockdownd_client_free(lckd);
    idevice_free(dev);
    return xml;
}

char *mo_ios_lockdown_get_xml(const char *udid, const char *domain, const char *key, int *out_err_code) {
    if (out_err_code) *out_err_code = 0;
    idevice_t dev = NULL;
    int derr = open_usb_device(udid, &dev);
    if (derr != IDEVICE_E_SUCCESS || !dev) {
        if (out_err_code) *out_err_code = derr;
        return NULL;
    }

    lockdownd_client_t lckd = NULL;
    lockdownd_error_t lerr = lockdownd_client_new_with_handshake(dev, &lckd, MO_CLIENT_LABEL);
    if (lerr != LOCKDOWN_E_SUCCESS || !lckd) {
        if (out_err_code) *out_err_code = (int)lerr;
        idevice_free(dev);
        return NULL;
    }

    const char *dom = (domain && domain[0] != '\0') ? domain : NULL;
    const char *k = (key && key[0] != '\0') ? key : NULL;
    plist_t node = NULL;
    lerr = lockdownd_get_value(lckd, dom, k, &node);
    char *xml = NULL;
    if (lerr == LOCKDOWN_E_SUCCESS && node) {
        xml = plist_to_malloc_xml(node);
    } else if (out_err_code) {
        *out_err_code = (int)lerr;
    }

    if (node) plist_free(node);
    lockdownd_client_free(lckd);
    idevice_free(dev);
    return xml;
}

// MARK: - Diagnostics Relay (IORegistry: Battery, NVMe, Charger)

char *mo_ios_diagnostics_ioreg_xml(const char *udid, const char *entry_name, const char *entry_class, int *out_err_code) {
    if (out_err_code) *out_err_code = 0;
    idevice_t dev = NULL;
    int derr = open_usb_device(udid, &dev);
    if (derr != IDEVICE_E_SUCCESS || !dev) {
        if (out_err_code) *out_err_code = derr;
        return NULL;
    }

    diagnostics_relay_client_t diag = NULL;
    diagnostics_relay_error_t err = diagnostics_relay_client_start_service(dev, &diag, MO_CLIENT_LABEL);
    if (err != DIAGNOSTICS_RELAY_E_SUCCESS || !diag) {
        if (out_err_code) *out_err_code = (int)err;
        idevice_free(dev);
        return NULL;
    }

    const char *ename = (entry_name && entry_name[0] != '\0') ? entry_name : NULL;
    const char *eclass = (entry_class && entry_class[0] != '\0') ? entry_class : NULL;
    plist_t res = NULL;
    err = diagnostics_relay_query_ioregistry_entry(diag, ename, eclass, &res);
    char *xml = NULL;
    if (err == DIAGNOSTICS_RELAY_E_SUCCESS && res) {
        xml = plist_to_malloc_xml(res);
    } else if (out_err_code) {
        *out_err_code = (int)err;
    }

    if (res) plist_free(res);
    diagnostics_relay_goodbye(diag);
    diagnostics_relay_client_free(diag);
    idevice_free(dev);
    return xml;
}

// MARK: - Installation Proxy (Single-Session & One-Shot)

char *mo_ios_instproxy_list_apps_xml(const char *udid, const char *application_type, int show_placeholders, int *out_err_code) {
    if (out_err_code) *out_err_code = 0;
    idevice_t dev = NULL;
    int derr = open_usb_device(udid, &dev);
    if (derr != IDEVICE_E_SUCCESS || !dev) {
        if (out_err_code) *out_err_code = derr;
        return NULL;
    }

    instproxy_client_t ipc = NULL;
    instproxy_error_t err = instproxy_client_start_service(dev, &ipc, MO_CLIENT_LABEL);
    if (err != INSTPROXY_E_SUCCESS || !ipc) {
        if (out_err_code) *out_err_code = (int)err;
        idevice_free(dev);
        return NULL;
    }

    plist_t opts = plist_new_dict();
    plist_dict_set_item(opts, "ApplicationType", plist_new_string(application_type ? application_type : "User"));
    if (show_placeholders) {
        plist_dict_set_item(opts, "ShowPlaceholders", plist_new_bool(1));
    }
    plist_t attrs = plist_new_array();
    plist_array_append_item(attrs, plist_new_string("CFBundleIdentifier"));
    plist_array_append_item(attrs, plist_new_string("CFBundleDisplayName"));
    plist_array_append_item(attrs, plist_new_string("CFBundleName"));
    plist_array_append_item(attrs, plist_new_string("CFBundleShortVersionString"));
    plist_array_append_item(attrs, plist_new_string("UIFileSharingEnabled"));
    plist_array_append_item(attrs, plist_new_string("IsDemotedApp"));
    plist_dict_set_item(opts, "ReturnAttributes", attrs);

    plist_t res = NULL;
    err = instproxy_lookup(ipc, NULL, opts, &res);
    char *xml = NULL;
    if (err == INSTPROXY_E_SUCCESS && res) {
        xml = plist_to_malloc_xml(res);
    } else if (out_err_code) {
        *out_err_code = (int)err;
    }

    if (res) plist_free(res);
    plist_free(opts);
    instproxy_client_free(ipc);
    idevice_free(dev);
    return xml;
}

mo_ios_instproxy_session_t *mo_ios_instproxy_open(const char *udid, int *out_err_code) {
    if (out_err_code) *out_err_code = 0;
    idevice_t dev = NULL;
    int derr = open_usb_device(udid, &dev);
    if (derr != IDEVICE_E_SUCCESS || !dev) {
        if (out_err_code) *out_err_code = derr;
        return NULL;
    }
    instproxy_client_t ipc = NULL;
    instproxy_error_t err = instproxy_client_start_service(dev, &ipc, MO_CLIENT_LABEL);
    if (err != INSTPROXY_E_SUCCESS || !ipc) {
        if (out_err_code) *out_err_code = (int)err;
        idevice_free(dev);
        return NULL;
    }
    mo_ios_instproxy_session_t *sess = (mo_ios_instproxy_session_t *)calloc(1, sizeof(mo_ios_instproxy_session_t));
    if (!sess) {
        instproxy_client_free(ipc);
        idevice_free(dev);
        return NULL;
    }
    sess->dev = dev;
    sess->ipc = ipc;
    return sess;
}

char *mo_ios_instproxy_session_lookup_sizes_xml(
    mo_ios_instproxy_session_t *session,
    const char * const *bundle_ids,
    int count,
    int show_placeholders,
    int *out_err_code
) {
    if (out_err_code) *out_err_code = 0;
    if (!session || !session->ipc || !bundle_ids || count <= 0) {
        if (out_err_code) *out_err_code = INSTPROXY_E_INVALID_ARG;
        return NULL;
    }

    const char **appids = (const char **)calloc((size_t)count + 1, sizeof(char *));
    if (!appids) return NULL;
    for (int i = 0; i < count; i++) {
        appids[i] = bundle_ids[i];
    }
    appids[count] = NULL;

    plist_t opts = plist_new_dict();
    if (show_placeholders) {
        plist_dict_set_item(opts, "ShowPlaceholders", plist_new_bool(1));
    }
    plist_t attrs = plist_new_array();
    plist_array_append_item(attrs, plist_new_string("CFBundleIdentifier"));
    plist_array_append_item(attrs, plist_new_string("StaticDiskUsage"));
    plist_array_append_item(attrs, plist_new_string("DynamicDiskUsage"));
    plist_dict_set_item(opts, "ReturnAttributes", attrs);

    plist_t res = NULL;
    instproxy_error_t err = instproxy_lookup(session->ipc, appids, opts, &res);
    char *xml = NULL;
    if (err == INSTPROXY_E_SUCCESS && res) {
        xml = plist_to_malloc_xml(res);
    } else if (out_err_code) {
        *out_err_code = (int)err;
    }

    free(appids);
    if (res) plist_free(res);
    plist_free(opts);
    return xml;
}

void mo_ios_instproxy_close(mo_ios_instproxy_session_t *session) {
    if (!session) return;
    if (session->ipc) instproxy_client_free(session->ipc);
    if (session->dev) idevice_free(session->dev);
    free(session);
}

char *mo_ios_instproxy_lookup_sizes_xml(const char *udid, const char * const *bundle_ids, int count, int show_placeholders, int *out_err_code) {
    mo_ios_instproxy_session_t *sess = mo_ios_instproxy_open(udid, out_err_code);
    if (!sess) return NULL;
    char *xml = mo_ios_instproxy_session_lookup_sizes_xml(sess, bundle_ids, count, show_placeholders, out_err_code);
    mo_ios_instproxy_close(sess);
    return xml;
}

int mo_ios_instproxy_uninstall(const char *udid, const char *bundle_id) {
    if (!bundle_id || bundle_id[0] == '\0') return INSTPROXY_E_INVALID_ARG;
    idevice_t dev = NULL;
    int derr = open_usb_device(udid, &dev);
    if (derr != IDEVICE_E_SUCCESS || !dev) return derr;

    instproxy_client_t ipc = NULL;
    instproxy_error_t err = instproxy_client_start_service(dev, &ipc, MO_CLIENT_LABEL);
    if (err != INSTPROXY_E_SUCCESS || !ipc) {
        idevice_free(dev);
        return (int)err;
    }

    err = instproxy_uninstall(ipc, bundle_id, NULL, NULL, NULL);
    instproxy_client_free(ipc);
    idevice_free(dev);
    return (int)err;
}

// MARK: - AFC Helpers & Media Directory Sizing

static int afc_stat_entry(afc_client_t afc, const char *path, int64_t *out_size, int *out_is_dir) {
    if (out_size) *out_size = 0;
    if (out_is_dir) *out_is_dir = 0;

    char **info = NULL;
    afc_error_t err = afc_get_file_info(afc, path, &info);
    if (err != AFC_E_SUCCESS || !info) {
        return (int)err;
    }
    for (int i = 0; info[i] && info[i + 1]; i += 2) {
        if (strcmp(info[i], "st_size") == 0 && out_size) {
            *out_size = strtoll(info[i + 1], NULL, 10);
        } else if (strcmp(info[i], "st_ifmt") == 0 && out_is_dir) {
            if (strcmp(info[i + 1], "S_IFDIR") == 0) {
                *out_is_dir = 1;
            }
        }
    }
    afc_dictionary_free(info);
    return AFC_E_SUCCESS;
}

static void afc_walk_size_recursive(afc_client_t afc, const char *path, int depth, int max_depth, int64_t *total_bytes, int *file_count, int *visited_cap) {
    if (*visited_cap <= 0) return;
    char **entries = NULL;
    if (afc_read_directory(afc, path, &entries) != AFC_E_SUCCESS || !entries) {
        return;
    }
    for (int i = 0; entries[i]; i++) {
        if (*visited_cap <= 0) break;
        const char *name = entries[i];
        if (strcmp(name, ".") == 0 || strcmp(name, "..") == 0) continue;

        size_t plen = strlen(path);
        size_t nlen = strlen(name);
        char *child = (char *)malloc(plen + nlen + 2);
        if (!child) continue;
        if (plen > 0 && path[plen - 1] == '/') {
            snprintf(child, plen + nlen + 2, "%s%s", path, name);
        } else {
            snprintf(child, plen + nlen + 2, "%s/%s", path, name);
        }

        (*visited_cap)--;
        int64_t sz = 0;
        int is_dir = 0;
        if (afc_stat_entry(afc, child, &sz, &is_dir) == AFC_E_SUCCESS) {
            if (is_dir) {
                if (depth < max_depth) {
                    afc_walk_size_recursive(afc, child, depth + 1, max_depth, total_bytes, file_count, visited_cap);
                }
            } else {
                *total_bytes += sz;
                (*file_count)++;
            }
        }
        free(child);
    }
    afc_dictionary_free(entries);
}

char *mo_ios_afc_device_info_xml(const char *udid, int *out_err_code) {
    if (out_err_code) *out_err_code = 0;
    idevice_t dev = NULL;
    int derr = open_usb_device(udid, &dev);
    if (derr != IDEVICE_E_SUCCESS || !dev) {
        if (out_err_code) *out_err_code = derr;
        return NULL;
    }

    afc_client_t afc = NULL;
    afc_error_t err = afc_client_start_service(dev, &afc, MO_CLIENT_LABEL);
    if (err != AFC_E_SUCCESS || !afc) {
        if (out_err_code) *out_err_code = (int)err;
        idevice_free(dev);
        return NULL;
    }

    plist_t info = NULL;
    err = afc_get_device_info_plist(afc, &info);
    char *xml = NULL;
    if (err == AFC_E_SUCCESS && info) {
        xml = plist_to_malloc_xml(info);
    } else if (out_err_code) {
        *out_err_code = (int)err;
    }

    if (info) plist_free(info);
    afc_client_free(afc);
    idevice_free(dev);
    return xml;
}

int64_t mo_ios_afc_dir_size(const char *udid, const char *path, int max_depth, int *out_file_count) {
    if (out_file_count) *out_file_count = 0;
    if (!path || path[0] == '\0') return -1;

    idevice_t dev = NULL;
    if (open_usb_device(udid, &dev) != IDEVICE_E_SUCCESS || !dev) return -1;

    afc_client_t afc = NULL;
    if (afc_client_start_service(dev, &afc, MO_CLIENT_LABEL) != AFC_E_SUCCESS || !afc) {
        idevice_free(dev);
        return -1;
    }

    int64_t total = 0;
    int files = 0;
    int cap = 15000;
    afc_walk_size_recursive(afc, path, 0, max_depth > 0 ? max_depth : 3, &total, &files, &cap);
    if (out_file_count) *out_file_count = files;

    afc_client_free(afc);
    idevice_free(dev);
    return total;
}

// MARK: - Crash Logs & Analytics Telemetry (com.apple.crashreportcopymobile)

static int start_crashreport_afc(idevice_t dev, afc_client_t *out_afc) {
    *out_afc = NULL;
    lockdownd_client_t lckd = NULL;
    lockdownd_error_t lerr = lockdownd_client_new_with_handshake(dev, &lckd, MO_CLIENT_LABEL);
    if (lerr != LOCKDOWN_E_SUCCESS || !lckd) return (int)lerr;

    lockdownd_service_descriptor_t mover_svc = NULL;
    if (lockdownd_start_service(lckd, "com.apple.crashreportmover", &mover_svc) == LOCKDOWN_E_SUCCESS && mover_svc) {
        idevice_connection_t conn = NULL;
        if (idevice_connect(dev, mover_svc->port, &conn) == IDEVICE_E_SUCCESS && conn) {
            char ping[8] = {0};
            uint32_t recvd = 0;
            idevice_connection_receive_timeout(conn, ping, sizeof(ping) - 1, &recvd, 2000);
            idevice_disconnect(conn);
        }
        lockdownd_service_descriptor_free(mover_svc);
    }

    lockdownd_service_descriptor_t svc = NULL;
    lerr = lockdownd_start_service(lckd, "com.apple.crashreportcopymobile", &svc);
    lockdownd_client_free(lckd);
    if (lerr != LOCKDOWN_E_SUCCESS || !svc) return (int)lerr;

    afc_error_t aerr = afc_client_new(dev, svc, out_afc);
    lockdownd_service_descriptor_free(svc);
    return (int)aerr;
}

static int should_copy_diagnostic_file(const char *name) {
    if (!name) return 0;
    if (strncasecmp(name, "Analytics-", 10) == 0 && strstr(name, "session") == NULL) return 1;
    if (strncasecmp(name, "JetsamEvent", 11) == 0) return 1;
    if (strstr(name, "diskwrites_resource") != NULL) return 1;
    if (strstr(name, "cpu_resource") != NULL) return 1;
    if (strcasestr(name, "panic") != NULL) return 1;
    if (strncasecmp(name, "ResetCounter", 12) == 0) return 1;
    size_t len = strlen(name);
    int is_ips = (len > 4 && strcmp(name + len - 4, ".ips") == 0);
    if (is_ips &&
        strncmp(name, "SFA-", 4) != 0 &&
        strncmp(name, "SiriSearch", 10) != 0 &&
        strncmp(name, "xp_amp_", 7) != 0 &&
        strncmp(name, "proactive_event", 15) != 0 &&
        strncmp(name, "WiFiConnection", 14) != 0 &&
        strncmp(name, "DifferentialPrivacy", 19) != 0 &&
        strncmp(name, "stacks", 6) != 0) {
        return 1;
    }
    return 0;
}

static int afc_copy_file_to_local(afc_client_t afc, const char *remote_path, const char *local_path, int64_t max_bytes) {
    uint64_t handle = 0;
    if (afc_file_open(afc, remote_path, AFC_FOPEN_RDONLY, &handle) != AFC_E_SUCCESS) {
        return -1;
    }
    FILE *fp = fopen(local_path, "wb");
    if (!fp) {
        afc_file_close(afc, handle);
        return -1;
    }
    char buf[65536];
    int64_t total = 0;
    while (total < max_bytes) {
        uint32_t to_read = (uint32_t)((max_bytes - total) < (int64_t)sizeof(buf) ? (max_bytes - total) : (int64_t)sizeof(buf));
        uint32_t nread = 0;
        afc_error_t rerr = afc_file_read(afc, handle, buf, to_read, &nread);
        if (rerr != AFC_E_SUCCESS || nread == 0) break;
        fwrite(buf, 1, nread, fp);
        total += nread;
    }
    fclose(fp);
    afc_file_close(afc, handle);
    return 0;
}

static void append_line(char **buf, size_t *used, size_t *cap, const char *line) {
    size_t len = strlen(line);
    if (*used + len + 2 >= *cap) {
        *cap = (*used + len + 2) * 2;
        char *nbuf = (char *)realloc(*buf, *cap);
        if (!nbuf) return;
        *buf = nbuf;
    }
    if (*used > 0) {
        (*buf)[(*used)++] = '\n';
    }
    memcpy(*buf + *used, line, len);
    *used += len;
    (*buf)[*used] = '\0';
}

char *mo_ios_crashlogs_collect(
    const char *udid,
    const char *local_dest_dir,
    int64_t *out_total_bytes,
    int *out_total_count,
    int *out_err_code
) {
    if (out_total_bytes) *out_total_bytes = 0;
    if (out_total_count) *out_total_count = 0;
    if (out_err_code) *out_err_code = 0;

    idevice_t dev = NULL;
    int derr = open_usb_device(udid, &dev);
    if (derr != IDEVICE_E_SUCCESS || !dev) {
        if (out_err_code) *out_err_code = derr;
        return NULL;
    }

    afc_client_t afc = NULL;
    int serr = start_crashreport_afc(dev, &afc);
    if (serr != 0 || !afc) {
        if (out_err_code) *out_err_code = serr;
        idevice_free(dev);
        return NULL;
    }

    if (local_dest_dir && local_dest_dir[0] != '\0') {
        mkdir(local_dest_dir, 0755);
        char retired_local[1024];
        snprintf(retired_local, sizeof(retired_local), "%s/Retired", local_dest_dir);
        mkdir(retired_local, 0755);
    }

    size_t cap = 4096;
    size_t used = 0;
    char *list_buf = (char *)malloc(cap);
    if (list_buf) list_buf[0] = '\0';

    const char *scan_dirs[2] = { "/", "/Retired" };
    int copied_count = 0;
    int copied_analytics = 0;

    for (int d = 0; d < 2; d++) {
        const char *dir = scan_dirs[d];
        char **entries = NULL;
        if (afc_read_directory(afc, dir, &entries) != AFC_E_SUCCESS || !entries) {
            continue;
        }
        for (int i = 0; entries[i]; i++) {
            const char *name = entries[i];
            if (strcmp(name, ".") == 0 || strcmp(name, "..") == 0) continue;

            char remote[1024];
            if (strcmp(dir, "/") == 0) {
                snprintf(remote, sizeof(remote), "/%s", name);
            } else {
                snprintf(remote, sizeof(remote), "%s/%s", dir, name);
            }

            int64_t sz = 0;
            int is_dir = 0;
            if (afc_stat_entry(afc, remote, &sz, &is_dir) != AFC_E_SUCCESS || is_dir) {
                continue;
            }
            if (out_total_bytes) *out_total_bytes += sz;
            if (out_total_count) (*out_total_count)++;
            if (list_buf) append_line(&list_buf, &used, &cap, remote);

            if (local_dest_dir && local_dest_dir[0] != '\0' && copied_count < 60 && should_copy_diagnostic_file(name)) {
                int is_analytics = (strncasecmp(name, "Analytics-", 10) == 0);
                if (is_analytics && copied_analytics >= 2) continue;
                char local_path[1400];
                if (strcmp(dir, "/") == 0) {
                    snprintf(local_path, sizeof(local_path), "%s/%s", local_dest_dir, name);
                } else {
                    snprintf(local_path, sizeof(local_path), "%s/Retired/%s", local_dest_dir, name);
                }
                if (afc_copy_file_to_local(afc, remote, local_path, 4 * 1024 * 1024) == 0) {
                    copied_count++;
                    if (is_analytics) copied_analytics++;
                }
            }
        }
        afc_dictionary_free(entries);
    }

    afc_client_free(afc);
    idevice_free(dev);
    return list_buf;
}

int mo_ios_crashlogs_clear(const char *udid, int *out_removed_count, int64_t *out_removed_bytes) {
    if (out_removed_count) *out_removed_count = 0;
    if (out_removed_bytes) *out_removed_bytes = 0;

    idevice_t dev = NULL;
    int derr = open_usb_device(udid, &dev);
    if (derr != IDEVICE_E_SUCCESS || !dev) return derr;

    afc_client_t afc = NULL;
    int serr = start_crashreport_afc(dev, &afc);
    if (serr != 0 || !afc) {
        idevice_free(dev);
        return serr;
    }

    const char *scan_dirs[2] = { "/", "/Retired" };
    for (int d = 0; d < 2; d++) {
        const char *dir = scan_dirs[d];
        char **entries = NULL;
        if (afc_read_directory(afc, dir, &entries) != AFC_E_SUCCESS || !entries) {
            continue;
        }
        for (int i = 0; entries[i]; i++) {
            const char *name = entries[i];
            if (strcmp(name, ".") == 0 || strcmp(name, "..") == 0) continue;

            char remote[1024];
            if (strcmp(dir, "/") == 0) {
                snprintf(remote, sizeof(remote), "/%s", name);
            } else {
                snprintf(remote, sizeof(remote), "%s/%s", dir, name);
            }

            int64_t sz = 0;
            int is_dir = 0;
            if (afc_stat_entry(afc, remote, &sz, &is_dir) == AFC_E_SUCCESS && !is_dir) {
                if (afc_remove_path(afc, remote) == AFC_E_SUCCESS) {
                    if (out_removed_count) (*out_removed_count)++;
                    if (out_removed_bytes) *out_removed_bytes += sz;
                }
            }
        }
        afc_dictionary_free(entries);
    }

    afc_client_free(afc);
    idevice_free(dev);
    return 0;
}

// MARK: - HouseArrest (UIFileSharingEnabled App Documents)

static int open_house_arrest_documents(idevice_t dev, const char *bundle_id, house_arrest_client_t *out_ha, afc_client_t *out_afc) {
    *out_ha = NULL;
    *out_afc = NULL;

    house_arrest_error_t herr = house_arrest_client_start_service(dev, out_ha, MO_CLIENT_LABEL);
    if (herr != HOUSE_ARREST_E_SUCCESS || !*out_ha) return (int)herr;

    herr = house_arrest_send_command(*out_ha, "VendDocuments", bundle_id);
    if (herr != HOUSE_ARREST_E_SUCCESS) {
        house_arrest_client_free(*out_ha);
        *out_ha = NULL;
        return (int)herr;
    }

    plist_t res = NULL;
    herr = house_arrest_get_result(*out_ha, &res);
    if (herr != HOUSE_ARREST_E_SUCCESS || !res) {
        if (res) plist_free(res);
        house_arrest_client_free(*out_ha);
        *out_ha = NULL;
        return (int)(herr != HOUSE_ARREST_E_SUCCESS ? herr : HOUSE_ARREST_E_UNKNOWN_ERROR);
    }

    plist_t err_node = plist_dict_get_item(res, "Error");
    if (err_node != NULL) {
        plist_free(res);
        house_arrest_client_free(*out_ha);
        *out_ha = NULL;
        return HOUSE_ARREST_E_INVALID_MODE;
    }
    plist_free(res);

    afc_error_t aerr = afc_client_new_from_house_arrest_client(*out_ha, out_afc);
    if (aerr != AFC_E_SUCCESS || !*out_afc) {
        house_arrest_client_free(*out_ha);
        *out_ha = NULL;
        return (int)aerr;
    }
    return 0;
}

char *mo_ios_house_arrest_list_docs_xml(const char *udid, const char *bundle_id, int *out_err_code) {
    if (out_err_code) *out_err_code = 0;
    if (!bundle_id || bundle_id[0] == '\0') {
        if (out_err_code) *out_err_code = -1;
        return NULL;
    }

    idevice_t dev = NULL;
    int derr = open_usb_device(udid, &dev);
    if (derr != IDEVICE_E_SUCCESS || !dev) {
        if (out_err_code) *out_err_code = derr;
        return NULL;
    }

    house_arrest_client_t ha = NULL;
    afc_client_t afc = NULL;
    int oerr = open_house_arrest_documents(dev, bundle_id, &ha, &afc);
    if (oerr != 0) {
        if (out_err_code) *out_err_code = oerr;
        idevice_free(dev);
        return NULL;
    }

    plist_t arr = plist_new_array();
    char **entries = NULL;
    if (afc_read_directory(afc, "/Documents", &entries) == AFC_E_SUCCESS && entries) {
        for (int i = 0; entries[i]; i++) {
            const char *name = entries[i];
            if (strcmp(name, ".") == 0 || strcmp(name, "..") == 0) continue;
            if (name[0] == '.') continue;

            char full[1024];
            snprintf(full, sizeof(full), "/Documents/%s", name);
            int64_t sz = 0;
            int is_dir = 0;
            if (afc_stat_entry(afc, full, &sz, &is_dir) == AFC_E_SUCCESS) {
                if (is_dir) {
                    int64_t dsz = 0;
                    int fcnt = 0;
                    int cap = 3000;
                    afc_walk_size_recursive(afc, full, 0, 3, &dsz, &fcnt, &cap);
                    sz = dsz;
                }
                plist_t item = plist_new_dict();
                plist_dict_set_item(item, "name", plist_new_string(name));
                plist_dict_set_item(item, "path", plist_new_string(full));
                plist_dict_set_item(item, "is_dir", plist_new_bool(is_dir ? 1 : 0));
                plist_dict_set_item(item, "size", plist_new_int(sz));
                plist_array_append_item(arr, item);
            }
        }
        afc_dictionary_free(entries);
    }

    char *xml = plist_to_malloc_xml(arr);
    plist_free(arr);
    afc_client_free(afc);
    house_arrest_client_free(ha);
    idevice_free(dev);
    return xml;
}

static int validate_safe_documents_path(const char *remote_path) {
    if (!remote_path) return 0;
    if (strncmp(remote_path, "/Documents/", 11) != 0) return 0;
    if (strlen(remote_path) <= 11) return 0;
    if (strstr(remote_path, "..") != NULL) return 0;
    return 1;
}

int mo_ios_house_arrest_export_file(const char *udid, const char *bundle_id, const char *remote_path, const char *local_dest_path) {
    if (!bundle_id || !local_dest_path || !validate_safe_documents_path(remote_path)) {
        return -1;
    }
    idevice_t dev = NULL;
    int derr = open_usb_device(udid, &dev);
    if (derr != IDEVICE_E_SUCCESS || !dev) return derr;

    house_arrest_client_t ha = NULL;
    afc_client_t afc = NULL;
    int oerr = open_house_arrest_documents(dev, bundle_id, &ha, &afc);
    if (oerr != 0) {
        idevice_free(dev);
        return oerr;
    }

    int rc = afc_copy_file_to_local(afc, remote_path, local_dest_path, 2LL * 1024 * 1024 * 1024);
    afc_client_free(afc);
    house_arrest_client_free(ha);
    idevice_free(dev);
    return rc;
}

int mo_ios_house_arrest_remove_path(const char *udid, const char *bundle_id, const char *remote_path) {
    if (!bundle_id || !validate_safe_documents_path(remote_path)) {
        return -1;
    }
    idevice_t dev = NULL;
    int derr = open_usb_device(udid, &dev);
    if (derr != IDEVICE_E_SUCCESS || !dev) return derr;

    house_arrest_client_t ha = NULL;
    afc_client_t afc = NULL;
    int oerr = open_house_arrest_documents(dev, bundle_id, &ha, &afc);
    if (oerr != 0) {
        idevice_free(dev);
        return oerr;
    }

    afc_error_t aerr = afc_remove_path_and_contents(afc, remote_path);
    afc_client_free(afc);
    house_arrest_client_free(ha);
    idevice_free(dev);
    return (int)aerr;
}

// MARK: - Provisioning Profiles (misagent)

char *mo_ios_misagent_list_profiles_xml(const char *udid, int *out_err_code) {
    if (out_err_code) *out_err_code = 0;
    idevice_t dev = NULL;
    int derr = open_usb_device(udid, &dev);
    if (derr != IDEVICE_E_SUCCESS || !dev) {
        if (out_err_code) *out_err_code = derr;
        return NULL;
    }

    misagent_client_t mis = NULL;
    misagent_error_t err = misagent_client_start_service(dev, &mis, MO_CLIENT_LABEL);
    if (err != MISAGENT_E_SUCCESS || !mis) {
        if (out_err_code) *out_err_code = (int)err;
        idevice_free(dev);
        return NULL;
    }

    plist_t raw_profiles = NULL;
    err = misagent_copy_all(mis, &raw_profiles);
    if (err != MISAGENT_E_SUCCESS || !raw_profiles) {
        if (out_err_code) *out_err_code = (int)err;
        misagent_client_free(mis);
        idevice_free(dev);
        return NULL;
    }

    plist_t out_arr = plist_new_array();
    uint32_t count = plist_array_get_size(raw_profiles);
    for (uint32_t i = 0; i < count; i++) {
        plist_t blob = plist_array_get_item(raw_profiles, i);
        if (!blob || plist_get_node_type(blob) != PLIST_DATA) continue;
        uint64_t blen = 0;
        const char *bptr = plist_get_data_ptr(blob, &blen);
        if (!bptr || blen < 32) continue;

        const char *start = (const char *)memmem(bptr, (size_t)blen, "<?xml", 5);
        if (!start) continue;
        size_t rem = (size_t)blen - (size_t)(start - bptr);
        const char *end = (const char *)memmem(start, rem, "</plist>", 8);
        if (!end) continue;
        uint32_t xml_len = (uint32_t)((end + 8) - start);

        plist_t parsed = NULL;
        if (plist_from_xml(start, xml_len, &parsed) == PLIST_ERR_SUCCESS && parsed) {
            plist_t meta = plist_new_dict();
            const char *keys[4] = { "UUID", "Name", "TeamName", "ExpirationDate" };
            for (int k = 0; k < 4; k++) {
                plist_t val = plist_dict_get_item(parsed, keys[k]);
                if (val) {
                    plist_dict_set_item(meta, keys[k], plist_copy(val));
                }
            }
            plist_array_append_item(out_arr, meta);
            plist_free(parsed);
        }
    }

    char *xml = plist_to_malloc_xml(out_arr);
    plist_free(out_arr);
    plist_free(raw_profiles);
    misagent_client_free(mis);
    idevice_free(dev);
    return xml;
}

int mo_ios_misagent_remove_profile(const char *udid, const char *profile_uuid) {
    if (!profile_uuid || profile_uuid[0] == '\0') return MISAGENT_E_INVALID_ARG;
    idevice_t dev = NULL;
    int derr = open_usb_device(udid, &dev);
    if (derr != IDEVICE_E_SUCCESS || !dev) return derr;

    misagent_client_t mis = NULL;
    misagent_error_t err = misagent_client_start_service(dev, &mis, MO_CLIENT_LABEL);
    if (err != MISAGENT_E_SUCCESS || !mis) {
        idevice_free(dev);
        return (int)err;
    }

    err = misagent_remove(mis, profile_uuid);
    misagent_client_free(mis);
    idevice_free(dev);
    return (int)err;
}
