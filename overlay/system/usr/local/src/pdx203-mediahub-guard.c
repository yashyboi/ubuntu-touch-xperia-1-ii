/*
 * pdx203-mediahub-guard: work around a NULL dereference in media-hub's
 * Hybris video sink.
 *
 * libMediaHub (lomiri::MediaHub hybris video sink) does:
 *     igbc = decoding_service_get_igraphicbufferconsumer();
 *     glc  = gl_consumer_create_by_id_with_igbc(texture_id, igbc);
 *     if (!igbc) qCritical(...);
 * When no decoder has handed the client an IGraphicBufferConsumer yet
 * (e.g. lomiri-camera-app loading its shutter sound at startup), igbc is
 * NULL and Android's GLConsumer/ConsumerBase constructor dereferences it,
 * crashing the app with SIGSEGV in libgui.so.
 *
 * This interposer returns NULL for a NULL igbc (libMediaHub already logs and
 * skips the sink in that case) and otherwise forwards to libmedia.so.1.
 *
 * Build: clang --target=aarch64-linux-gnu -O2 -shared -fPIC -nostdlib \
 *        -fuse-ld=lld -Wl,--allow-shlib-undefined -fno-stack-protector \
 *        -o pdx203-mediahub-guard.so pdx203-mediahub-guard.c
 */
#define RTLD_NEXT ((void *)-1l)
extern void *dlsym(void *, const char *);

typedef void *(*create_fn)(unsigned int, void *);

__attribute__((visibility("default")))
void *gl_consumer_create_by_id_with_igbc(unsigned int texture_id, void *igbc)
{
    static create_fn real;
    if (!igbc)
        return 0;
    if (!real)
        real = (create_fn)dlsym(RTLD_NEXT, "gl_consumer_create_by_id_with_igbc");
    return real ? real(texture_id, igbc) : 0;
}
