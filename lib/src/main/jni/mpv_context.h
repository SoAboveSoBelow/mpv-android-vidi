#pragma once

#include <jni.h>
#include <mpv/client.h>
#include <pthread.h>
#include <atomic>
#include "log.h"

struct MpvContext {
    mpv_handle *mpv;
    std::atomic<bool> event_thread_request_exit;
    pthread_t event_thread_id;
    jobject surface;
    // java instance reference
    jobject java_instance;

    MpvContext() : mpv(nullptr), event_thread_request_exit(false),
                   event_thread_id(0), surface(nullptr), java_instance(nullptr) {}
};

MpvContext* get_context(JNIEnv *env, jobject obj);

void set_context(JNIEnv *env, jobject obj, MpvContext *ctx);

/*
 * Holds a context alive for as long as it is in scope.
 *
 * Reading the nativeHandle field and then using what it pointed at were two
 * separate steps, with nothing stopping nativeDestroy() from freeing the
 * context in between. An instance being destroyed while any other thread was
 * inside a call on it was therefore a use-after-free - reported as
 * "pthread_mutex_lock called on a destroyed mutex", or a null SIGSEGV on
 * whichever thread lost the race. mpv's own event thread and the Kotlin
 * session scope (which runs on a background dispatcher and is cancelled
 * cooperatively, so it can still be mid-call when close() returns) both reach
 * these functions, so this is reachable from ordinary use.
 *
 * A reader here, the writer in nativeDestroy: destroy waits for every call in
 * flight to return, and a call that arrives after destroy sees a null handle.
 */
class CtxLock {
public:
    CtxLock(JNIEnv *env, jobject obj);
    ~CtxLock();

    MpvContext *get() const { return ctx; }

private:
    MpvContext *ctx;
};

/* Takes the writer side: used where the handle itself is written. */
class CtxWriteLock {
public:
    CtxWriteLock();
    ~CtxWriteLock();
};

/*
 * A context that is gone is not a programming error: a call can legitimately
 * arrive after close(), from a background coroutine or from mpv's own threads.
 * This used to die(), which calls exit(1) - so one late property read killed
 * the process. It returns instead, and the caller gets nothing back.
 */
#define CHECK_CTX(ctx) do { \
    if (__builtin_expect(!(ctx) || !(ctx)->mpv, 0)) { \
        ALOGV("libmpv call on a context that is gone; ignoring"); \
        return; \
    } \
    } while (0)

/* The same, for a function that has to return a value. */
#define CHECK_CTX_RET(ctx, value) do { \
    if (__builtin_expect(!(ctx) || !(ctx)->mpv, 0)) { \
        ALOGV("libmpv call on a context that is gone; ignoring"); \
        return (value); \
    } \
    } while (0)

