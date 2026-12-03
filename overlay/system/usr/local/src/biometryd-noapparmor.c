/*
 * LD_PRELOAD shim for Ubuntu Touch services (biometryd, media-hub) on
 * SELinux-only (non-AppArmor) kernels.
 *
 * When dbus-daemon is asked for GetConnectionAppArmorSecurityContext (or
 * security label) on a kernel running SELinux instead of AppArmor, it either
 * returns an AppArmorSecurityContextUnknown error or an Android SELinux label
 * like "u:r:kernel:s0". Both crash Ubuntu Touch's AppArmor profile parsers.
 *
 * This shim intercepts dbus_pending_call_steal_reply() and translates those
 * replies into a clean method return of "unconfined". It also interposes
 * aa_splitcon() so SELinux contexts read from GetConnectionCredentials are
 * reported as "unconfined" (media-hub-server).
 */

typedef struct DBusPendingCall DBusPendingCall;
typedef struct DBusMessage DBusMessage;
typedef unsigned int dbus_uint32_t;
typedef int dbus_bool_t;

#define RTLD_NEXT ((void *) -1L)
#define DBUS_MESSAGE_TYPE_METHOD_RETURN 2
#define DBUS_MESSAGE_TYPE_ERROR 3
#define DBUS_TYPE_INVALID 0
#define DBUS_TYPE_STRING ((int) 's')

extern void *dlsym(void *handle, const char *symbol);
extern int dbus_message_get_type(DBusMessage *message);
extern const char *dbus_message_get_error_name(DBusMessage *message);
extern const char *dbus_message_get_signature(DBusMessage *message);
extern dbus_uint32_t dbus_message_get_reply_serial(DBusMessage *message);
extern dbus_bool_t dbus_message_set_reply_serial(DBusMessage *message, dbus_uint32_t reply_serial);
extern DBusMessage *dbus_message_new(int message_type);
extern dbus_bool_t dbus_message_append_args(DBusMessage *message, int first_arg_type, ...);
extern dbus_bool_t dbus_message_get_args(DBusMessage *message, void *error, int first_arg_type, ...);
extern void dbus_message_unref(DBusMessage *message);

static int contains_apparmor(const char *s) {
    const char *needle = "AppArmor";
    if (!s) return 0;
    for (; *s; ++s) {
        const char *a = s, *b = needle;
        while (*a && *b && *a == *b) { ++a; ++b; }
        if (!*b) return 1;
    }
    return 0;
}

static int is_selinux_ctx(const char *s) {
    return s && s[0] == 'u' && s[1] == ':' && s[2] == 'r' && s[3] == ':';
}

static DBusMessage *make_unconfined_reply(DBusMessage *orig) {
    DBusMessage *ok = dbus_message_new(DBUS_MESSAGE_TYPE_METHOD_RETURN);
    if (!ok) return orig;
    const char *label = "unconfined";
    dbus_message_set_reply_serial(ok, dbus_message_get_reply_serial(orig));
    dbus_message_append_args(ok, DBUS_TYPE_STRING, &label, DBUS_TYPE_INVALID);
    dbus_message_unref(orig);
    return ok;
}

/*
 * media-hub-server reads the peer label from GetConnectionCredentials'
 * LinuxSecurityLabel (a byte array, so the reply rewrite below never sees it)
 * and splits it with libapparmor's aa_splitcon(). On this kernel that label
 * is an SELinux context such as "u:r:kernel:s0", which media-hub rejects as
 * an invalid profile and then crashes on (SIGSEGV on every Camera launch).
 * Report SELinux contexts as "unconfined", the same answer the dbus reply
 * rewrite gives. media-hub ignores the return value and reads the buffer it
 * passed in (aa_splitcon truncates in place), so rewrite that buffer too.
 * Android contexts ("u:r:<type>:s0") are always at least 10 characters.
 */
char *aa_splitcon(char *con, char **mode) {
    static char *(*real_splitcon)(char *, char **) = 0;
    static char unconfined[] = "unconfined";
    if (is_selinux_ctx(con)) {
        unsigned long len = 0;
        while (con[len]) len++;
        if (mode) *mode = 0;
        if (len >= sizeof(unconfined) - 1) {
            for (unsigned long i = 0; i < sizeof(unconfined); i++) con[i] = unconfined[i];
            return con;
        }
        return unconfined;
    }
    if (!real_splitcon) {
        real_splitcon = (char *(*)(char *, char **)) dlsym(RTLD_NEXT, "aa_splitcon");
    }
    if (!real_splitcon) {
        if (mode) *mode = 0;
        return con;
    }
    return real_splitcon(con, mode);
}

DBusMessage *dbus_pending_call_steal_reply(DBusPendingCall *pending) {
    static DBusMessage *(*real_steal)(DBusPendingCall *) = 0;
    if (!real_steal) {
        real_steal = (DBusMessage *(*)(DBusPendingCall *)) dlsym(RTLD_NEXT, "dbus_pending_call_steal_reply");
    }
    DBusMessage *reply = real_steal(pending);
    if (!reply) return reply;

    int type = dbus_message_get_type(reply);
    if (type == DBUS_MESSAGE_TYPE_ERROR) {
        if (contains_apparmor(dbus_message_get_error_name(reply))) {
            return make_unconfined_reply(reply);
        }
    } else if (type == DBUS_MESSAGE_TYPE_METHOD_RETURN) {
        const char *sig = dbus_message_get_signature(reply);
        if (sig && sig[0] == 's' && sig[1] == '\0') {
            const char *val = 0;
            if (dbus_message_get_args(reply, 0, DBUS_TYPE_STRING, &val, DBUS_TYPE_INVALID) && is_selinux_ctx(val)) {
                return make_unconfined_reply(reply);
            }
        }
    }
    return reply;
}
