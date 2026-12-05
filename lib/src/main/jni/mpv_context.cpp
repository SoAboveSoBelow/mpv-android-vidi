#define MPV_CONTEXT_IMPL
#include "mpv_context.h"
#include "jni_utils.h"
#include "log.h"

#include <shared_mutex>

static jfieldID nativeHandleField = nullptr;

void init_native_handle_field(JNIEnv *env, jobject obj) {
    if (nativeHandleField == nullptr) {
        jclass clazz = env->GetObjectClass(obj);
        if (!clazz) die("Failed to get MPV class from object");
        nativeHandleField = env->GetFieldID(clazz, "nativeHandle", "J");
        env->DeleteLocalRef(clazz);
        if (!nativeHandleField) die("Failed to get nativeHandle field ID");
    }
}

MpvContext* get_context(JNIEnv *env, jobject obj) {
    init_native_handle_field(env, obj);
    jlong handle = env->GetLongField(obj, nativeHandleField);
    return reinterpret_cast<MpvContext*>(handle);
}

/*
 * One lock for every instance rather than one per instance.
 *
 * Deliberate: the window being closed is between reading an instance's handle
 * and using it, and the readers are uncontended in practice - a property read
 * holds this for the length of one libmpv call. A per-instance lock would need
 * to be found through the very handle whose lifetime is in question, which is
 * the problem it is meant to solve.
 */
static std::shared_mutex ctx_lifetime_mutex;

CtxLock::CtxLock(JNIEnv *env, jobject obj) {
    ctx_lifetime_mutex.lock_shared();
    ctx = get_context(env, obj);
}

CtxLock::~CtxLock() {
    ctx_lifetime_mutex.unlock_shared();
}

CtxWriteLock::CtxWriteLock() {
    ctx_lifetime_mutex.lock();
}

CtxWriteLock::~CtxWriteLock() {
    ctx_lifetime_mutex.unlock();
}

void set_context(JNIEnv *env, jobject obj, MpvContext *ctx) {
    init_native_handle_field(env, obj);
    env->SetLongField(obj, nativeHandleField, reinterpret_cast<jlong>(ctx));
}

