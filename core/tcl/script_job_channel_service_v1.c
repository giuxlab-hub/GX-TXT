/* SPDX-License-Identifier: GPL-3.0-or-later
 * Additive leaf of the ORIGINAL ScriptJob request/channel owner.
 * Service one owned pipe's Tcl background output flush, never a general event
 * loop. The Tcl owner MUST disarm its verified writable script handler first.
 * No payload argument, process/channel creation, signal, Tcl evaluation, or
 * ownership transfer. The separate protected-send/credential ABI is untouched.
 */
#include <tcl.h>
#include <errno.h>
#include <limits.h>
#include <poll.h>
#include <stdint.h>
#include <string.h>

#if TCL_MAJOR_VERSION != 8 || TCL_MINOR_VERSION != 6 || defined(_WIN32)
#error "Owned writable service requires reviewed Unix Tcl 8.6 channels"
#endif

#define GX_SERVICE "::GX::ScriptJob::_serviceWritable"
#define GX_INFO "::GX::ScriptJob::_writableServiceInfo"
#define GX_REQUESTS "::GX::scriptJobRequests"
#define GX_MAX_PENDING 16777216

static void put(Tcl_Obj *object, const char *key, Tcl_Obj *value)
{
    (void)Tcl_DictObjPut(NULL, object, Tcl_NewStringObj(key, -1), value);
}
static Tcl_Obj *field(Tcl_Obj *object, const char *name)
{
    Tcl_Obj *key = Tcl_NewStringObj(name, -1), *value = NULL;
    Tcl_IncrRefCount(key);
    if (Tcl_DictObjGet(NULL, object, key, &value) != TCL_OK) value = NULL;
    Tcl_DecrRefCount(key);
    return value;
}
static int result(Tcl_Interp *ip, int ok, const char *code, int pending, int notified)
{
    Tcl_Obj *value = Tcl_NewDictObj();
    put(value, "ok", Tcl_NewBooleanObj(ok));
    put(value, "code", Tcl_NewStringObj(code, -1));
    put(value, "pending_bytes", Tcl_NewIntObj(pending));
    put(value, "notified", Tcl_NewBooleanObj(notified));
    Tcl_SetObjResult(ip, value);
    return TCL_OK; /* Expected refusal never copies payload-bearing diagnostics. */
}
static int option(Tcl_Channel channel, const char *name, const char *expected)
{
    Tcl_DString value;
    int same;
    Tcl_DStringInit(&value);
    same = Tcl_GetChannelOption(NULL, channel, name, &value) == TCL_OK
            && strcmp(Tcl_DStringValue(&value), expected) == 0;
    Tcl_DStringFree(&value);
    return same;
}
static int service(ClientData unused, Tcl_Interp *ip, int objc, Tcl_Obj *const objv[])
{
    Tcl_Obj *requests, *entry, *flag, *pipe;
    Tcl_Channel channel;
    const Tcl_ChannelType *type;
    const char *name;
    ClientData handle;
    struct pollfd descriptor;
    intptr_t number;
    int i, size, mode, enabled, pending, ready;
    (void)unused;
    if (objc != 2) return result(ip, 0, "ARITY", 0, 0);
    name = Tcl_GetStringFromObj(objv[1], &size);
    if (size < 13 || size > 64 || memcmp(name, "job-request-", 12)
            || name[12] < '1' || name[12] > '9') return result(ip, 0, "INACTIVE", 0, 0);
    for (i = 13; i < size; ++i)
        if (name[i] < '0' || name[i] > '9') return result(ip, 0, "INACTIVE", 0, 0);
    requests = Tcl_GetVar2Ex(ip, GX_REQUESTS, NULL, TCL_GLOBAL_ONLY);
    if (!requests || !(entry = field(requests, name))
            || !(flag = field(entry, "tracked_capture_done"))
            || Tcl_GetBooleanFromObj(NULL, flag, &enabled) != TCL_OK || !enabled
            || !(flag = field(entry, "writable_service_guard"))
            || Tcl_GetBooleanFromObj(NULL, flag, &enabled) != TCL_OK || !enabled
            || !(flag = field(entry, "cancelled")) || Tcl_GetCharLength(flag)
            || !(pipe = field(entry, "pipe"))) return result(ip, 0, "INACTIVE", 0, 0);
    name = Tcl_GetStringFromObj(pipe, &size);
    if (size < 5 || size > 32 || memcmp(name, "file", 4)) return result(ip, 0, "CHANNEL", 0, 0);
    for (i = 4; i < size; ++i)
        if (name[i] < '0' || name[i] > '9') return result(ip, 0, "CHANNEL", 0, 0);
    channel = Tcl_GetChannel(ip, name, &mode);
    if (!channel || (mode & (TCL_READABLE | TCL_WRITABLE)) != (TCL_READABLE | TCL_WRITABLE)
            || Tcl_GetChannelThread(channel) != Tcl_GetCurrentThread()
            || Tcl_GetTopChannel(channel) != channel || Tcl_GetStackedChannel(channel) != NULL
            || !(type = Tcl_GetChannelType(channel)) || !type->typeName
            || strcmp(type->typeName, "pipe") || !option(channel, "-blocking", "0")
            || !option(channel, "-buffering", "none") || !option(channel, "-encoding", "utf-8")
            || !option(channel, "-translation", "lf lf")) return result(ip, 0, "CHANNEL", 0, 0);
    pending = Tcl_OutputBuffered(channel);
    if (pending < 0 || pending > GX_MAX_PENDING) return result(ip, 0, "BUDGET", pending, 0);
    if (!pending) {
        /* Tcl8.6 can leave BG_FLUSH_SCHEDULED set after the call that drains
         * its final bytes. Only the original deferred-EOF phase may request
         * one fresh zero-at-entry writable notification to settle that state.
         * The same handler suppression and poll/error checks still apply.
         */
        flag = field(entry, "tracked_write_eof_pending");
        if (!flag || Tcl_GetBooleanFromObj(NULL, flag, &enabled) != TCL_OK || !enabled)
            return result(ip, 1, "IDLE", 0, 0);
    }
    if (Tcl_GetChannelHandle(channel, TCL_WRITABLE, &handle) != TCL_OK)
        return result(ip, 0, "CHANNEL", pending, 0);
    number = (intptr_t)handle;
    if (number < 0 || number > INT_MAX) return result(ip, 0, "CHANNEL", pending, 0);
    descriptor.fd = (int)number;
    descriptor.events = POLLOUT;
    descriptor.revents = 0;
    ready = poll(&descriptor, 1, 0);
    if (ready < 0 && errno == EINTR) return result(ip, 1, "BUSY", pending, 0);
    if (ready < 0) return result(ip, 0, "POLL", pending, 0);
    if (descriptor.revents & (POLLERR | POLLHUP | POLLNVAL))
        return result(ip, 0, "WRITE_FAILED", pending, 0);
    if (!ready || !(descriptor.revents & POLLOUT)) return result(ip, 1, "BUSY", pending, 0);
    /* Tcl8.6 Notify invokes handlers synchronously. Only its own queued-output
     * handler may receive WRITABLE here: the owning Tcl adapter has checked and
     * suppressed the exact writable script handler, without any event pump.
     * WRITABLE is never widened to READABLE/EXCEPTION. One nonblocking notify.
     */
    Tcl_NotifyChannel(channel, TCL_WRITABLE);
    if (Tcl_Flush(channel) != TCL_OK) return result(ip, 0, "WRITE_FAILED", Tcl_OutputBuffered(channel), 1);
    return result(ip, 1, "SERVICED", Tcl_OutputBuffered(channel), 1);
}
static int info(ClientData unused, Tcl_Interp *ip, int objc, Tcl_Obj *const objv[])
{
    Tcl_Obj *value;
    (void)unused;
    (void)objv;
    if (objc != 1) return result(ip, 0, "ARITY", 0, 0);
    value = Tcl_NewDictObj();
    put(value, "schema", Tcl_NewStringObj("gxtxt.script_job.writable_service.v1", -1));
    put(value, "request_owner", Tcl_NewStringObj(GX_REQUESTS, -1));
    put(value, "maximum_pending_bytes", Tcl_NewIntObj(GX_MAX_PENDING));
    put(value, "notification", Tcl_NewStringObj("owned_unstacked_pipe_writable_only", -1));
    put(value, "handler_policy", Tcl_NewStringObj("owner_disarms_verified_writable_script_handler", -1));
    put(value, "empty_notification", Tcl_NewStringObj("original_deferred_eof_settling_only", -1));
    put(value, "new_process_or_channel_owner", Tcl_NewBooleanObj(0));
    Tcl_SetObjResult(ip, value);
    return TCL_OK;
}
/* No SafeInit and no Script Bridge registration. Trusted bootstrap only. */
int Gxtxtscriptjobchannelservice_Init(Tcl_Interp *ip)
{
    Tcl_CmdInfo existing;
    int major, minor, patch, release;
    if (!Tcl_InitStubs(ip, "8.6", 0)) return TCL_ERROR;
    Tcl_GetVersion(&major, &minor, &patch, &release);
    if (major != 8 || minor != 6) return TCL_ERROR;
    if (Tcl_GetCommandInfo(ip, GX_SERVICE, &existing) || Tcl_GetCommandInfo(ip, GX_INFO, &existing)) return TCL_ERROR;
    if (!Tcl_FindNamespace(ip, "::GX", NULL, TCL_GLOBAL_ONLY)
            && !Tcl_CreateNamespace(ip, "::GX", NULL, NULL)) return TCL_ERROR;
    if (!Tcl_FindNamespace(ip, "::GX::ScriptJob", NULL, TCL_GLOBAL_ONLY)
            && !Tcl_CreateNamespace(ip, "::GX::ScriptJob", NULL, NULL)) return TCL_ERROR;
    (void)Tcl_CreateObjCommand(ip, GX_SERVICE, service, NULL, NULL);
    (void)Tcl_CreateObjCommand(ip, GX_INFO, info, NULL, NULL);
    if (Tcl_PkgProvide(ip, "gxtxt_script_job_channel_service", "1.0") != TCL_OK) {
        (void)Tcl_DeleteCommand(ip, GX_INFO);
        (void)Tcl_DeleteCommand(ip, GX_SERVICE);
        return TCL_ERROR;
    }
    return TCL_OK;
}
