// SPDX-License-Identifier: GPL-3.0-or-later
// Managed Linux event/capture controller. Original Tcl owners parse all data.
#include <tcl.h>
#include <openssl/evp.h>
#include <array>
#include <sys/inotify.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <sys/vfs.h>
#include <linux/magic.h>
#include <signal.h>
#include <poll.h>
#include <fcntl.h>
#include <unistd.h>
#include <cerrno>
#include <chrono>
#include <cstring>
#include <filesystem>
#include <iostream>
#include <map>
#include <optional>
#include <set>
#include <stdexcept>
#include <string>
#include <vector>

namespace fs = std::filesystem;
namespace {
struct Object {
    Tcl_Obj* p;
    explicit Object(Tcl_Obj* value): p(value) {Tcl_IncrRefCount(p);}
    ~Object() {Tcl_DecrRefCount(p);}
    Object(const Object&)=delete;
    Object& operator=(const Object&)=delete;
};
Tcl_Obj* text(const std::string& value) {return Tcl_NewStringObj(value.data(), static_cast<int>(value.size()));}
void call(Tcl_Interp* t, const std::vector<std::string>& words) {
    std::vector<Tcl_Obj*> args;
    for (const auto& word: words) {auto* p=text(word);Tcl_IncrRefCount(p);args.push_back(p);}
    const int status=Tcl_EvalObjv(t, static_cast<int>(args.size()), args.data(), TCL_EVAL_GLOBAL);
    for (auto* p: args) {Tcl_DecrRefCount(p);}
    if (status!=TCL_OK) {throw std::runtime_error(Tcl_GetStringResult(t));}
}
std::string list(const std::vector<std::string>& values) {
    Object result(Tcl_NewListObj(0,nullptr));
    for (const auto& value: values) {Tcl_ListObjAppendElement(nullptr,result.p,text(value));}
    return Tcl_GetString(result.p);
}
// Hash the exact bytes read by the Tcl metadata decoder, including embedded NULs.
int digestBytes(ClientData, Tcl_Interp* interp, int count, Tcl_Obj* const args[]) {
    if (count != 2) {
        Tcl_WrongNumArgs(interp, 1, args, "bytes");
        return TCL_ERROR;
    }
    int size = 0;
    const unsigned char* bytes = Tcl_GetByteArrayFromObj(args[1], &size);
    std::array<unsigned char, EVP_MAX_MD_SIZE> digest{};
    unsigned int length = 0;
    if (EVP_Digest(bytes, static_cast<size_t>(size), digest.data(), &length,
                   EVP_sha256(), nullptr) != 1 || length != 32) {
        Tcl_SetObjResult(interp, Tcl_NewStringObj("Catalog metadata SHA-256 failed", -1));
        return TCL_ERROR;
    }
    constexpr char digits[] = "0123456789abcdef";
    std::array<char, 64> hex{};
    for (unsigned int i = 0; i < length; ++i) {
        hex[2*i] = digits[digest[i] >> 4];
        hex[2*i+1] = digits[digest[i] & 15];
    }
    Tcl_SetObjResult(interp, Tcl_NewStringObj(hex.data(), static_cast<int>(hex.size())));
    return TCL_OK;
}
struct Descriptor {
    int fd=-1;
    explicit Descriptor(int value):fd(value) {}
    ~Descriptor() {if (fd>=0) {close(fd);}}
    Descriptor(const Descriptor&)=delete;
    Descriptor& operator=(const Descriptor&)=delete;
    void release() {if (fd>=0) {close(fd);fd=-1;}}
};
struct Identity {dev_t device;ino_t inode;};
Identity identity(const fs::path& path) {
    struct stat value{};
    if (stat(path.c_str(),&value)!=0 || !S_ISDIR(value.st_mode)) {throw std::runtime_error("Catalog Session directory is unavailable");}
    return {value.st_dev,value.st_ino};
}
bool same(Identity a,Identity b) {return a.device==b.device && a.inode==b.inode;}
bool sameRegistry(const struct stat& a,const struct stat& b) {
    return a.st_dev==b.st_dev && a.st_ino==b.st_ino && a.st_size==b.st_size &&
        a.st_mode==b.st_mode && a.st_nlink==b.st_nlink &&
        a.st_mtim.tv_sec==b.st_mtim.tv_sec && a.st_mtim.tv_nsec==b.st_mtim.tv_nsec &&
        a.st_ctim.tv_sec==b.st_ctim.tv_sec && a.st_ctim.tv_nsec==b.st_ctim.tv_nsec;
}

// This single-threaded worker never holds a file lease while idle or sending
// frames. Break an optional lease immediately for ordinary external writers.
volatile sig_atomic_t leaseFd=-1;
volatile sig_atomic_t leaseInterrupted=0;
void interruptRegistryLease(int) {
    const int saved=errno;
    leaseInterrupted=1;
    if (leaseFd>=0) {fcntl(leaseFd,F_SETLEASE,F_UNLCK);}
    errno=saved;
}
class RegistryLease {
    const fs::path& path;
    Descriptor file;
    bool admitted=false;
public:
    RegistryLease(const fs::path& canonical,bool enabled):path(canonical),
            file(enabled?open(canonical.c_str(),O_RDONLY|O_CLOEXEC|O_NOFOLLOW|O_NONBLOCK):-1) {
        struct stat observed{};
        struct statfs fsInfo{};
        if (file.fd<0 || fstat(file.fd,&observed)!=0 || fstatfs(file.fd,&fsInfo)!=0 ||
            fsInfo.f_type!=EXT4_SUPER_MAGIC || !S_ISREG(observed.st_mode) || observed.st_nlink!=1 ||
            observed.st_size<1 || observed.st_size>33554432) {return;}
        leaseInterrupted=0;leaseFd=file.fd;
        if (fcntl(file.fd,F_SETLEASE,F_RDLCK)==0) {admitted=true;}
        else {leaseFd=-1;}
    }
    ~RegistryLease() {release();}
    void release() {
        if (admitted) {
            leaseFd=-1;
            file.release();
            admitted=false;
        }
    }
    std::optional<struct stat> stamp() const {
        struct stat held{},named{};
        if (!admitted || leaseInterrupted || fcntl(file.fd,F_GETLEASE)!=F_RDLCK ||
            fstat(file.fd,&held)!=0 || lstat(path.c_str(),&named)!=0 ||
            !sameRegistry(held,named) || leaseInterrupted) {return std::nullopt;}
        return held;
    }
};
class Worker {
    Tcl_Interp* t;
    fs::path session;
    fs::path registry;
    Identity incarnation;
    Descriptor notifications;
    std::map<int,std::string> watches;
    std::set<std::string> watched;
    std::map<std::string,Identity> watchIdentities;
    std::set<int> expectedIgnored;
    std::string input;
    std::string hostRevision="0";
    std::string nativeInstance;
    unsigned long long sourceGeneration=0;
    unsigned long long registryAdmission=0;
    std::optional<struct stat> registryGeneration;
    bool leaseSignalReady=false;
    bool busyReported=false;
    bool registryReadmissionRequested=false;
    enum class Capture {complete,busy,uncertain};
    static constexpr uint32_t mask=IN_CLOSE_WRITE|IN_MOVED_TO|IN_MOVED_FROM|IN_CREATE|IN_DELETE|IN_DELETE_SELF|IN_MOVE_SELF|IN_UNMOUNT|IN_ATTRIB;
public:
    Worker(Tcl_Interp* interpreter,const fs::path& directory):t(interpreter),session(fs::canonical(directory)),
        registry(session/"metadata/datasets.ini"),incarnation(identity(session)),notifications(inotify_init1(IN_CLOEXEC|IN_NONBLOCK)) {
        nativeInstance="native_"+std::to_string(getpid())+"_"+std::to_string(std::chrono::steady_clock::now().time_since_epoch().count());
        if (notifications.fd<0) {throw std::runtime_error("Linux catalog notifications unavailable");}
        struct sigaction leaseSignal{};
        sigset_t signalMask{};
        leaseSignal.sa_handler=interruptRegistryLease;
        sigemptyset(&leaseSignal.sa_mask);
        leaseSignalReady=sigprocmask(SIG_SETMASK,nullptr,&signalMask)==0 &&
            sigismember(&signalMask,SIGIO)==0 && sigaction(SIGIO,&leaseSignal,nullptr)==0;
        for (const auto& path:{session,session/"metadata",session/"metadata/datasets",session/"metadata/.dataset_transactions"}) {watch(path);}
    }
    void watch(const fs::path& path) {
        const auto name=path.string();
        if (!fs::is_directory(path)) {return;}
        const auto observed=identity(path);
        if (watched.count(name)) {
            if (same(watchIdentities.at(name),observed)) {return;}
            for (auto it=watches.begin();it!=watches.end();) {
                if (it->second!=name) {++it;continue;}
                if (inotify_rm_watch(notifications.fd,it->first)==0) {expectedIgnored.insert(it->first);}
                it=watches.erase(it);
            }
            watched.erase(name);watchIdentities.erase(name);
            if (path==registry.parent_path() || path==session) {registryGeneration.reset();}
        }
        if (watched.size()>=8192) {throw std::runtime_error("Catalog notification directory budget exceeded");}
        const uint32_t registryChanges=path==registry.parent_path()?IN_MODIFY:0;
        const int wd=inotify_add_watch(notifications.fd,path.c_str(),mask|registryChanges|IN_ONLYDIR);
        if (wd<0) {throw std::runtime_error("Cannot watch a catalog directory");}
        watches[wd]=name;watched.insert(name);watchIdentities[name]=observed;
    }
    bool registryCoverage() const {
        const auto metadata=registry.parent_path();
        const auto found=watchIdentities.find(metadata.string());
        struct stat actual{};
        return leaseSignalReady && found!=watchIdentities.end() &&
            lstat(metadata.c_str(),&actual)==0 && S_ISDIR(actual.st_mode) &&
            same(found->second,{actual.st_dev,actual.st_ino});
    }
    bool registryMemoryAllowed(const struct stat& value) const {
        if (value.st_size<=4194304) {return true;}
        try {
            call(t,{"::GX::_sessionInspectionLargeCacheAvailable"});
            int available=0;
            return Tcl_GetBooleanFromObj(t,Tcl_GetObjResult(t),&available)==TCL_OK && available;
        } catch (const std::exception&) {return false;}
    }
    void emit(const std::string& value) {
        std::cout<<value<<'\n'<<std::flush;
        if (!std::cout) {throw std::runtime_error("Catalog managed output closed");}
    }
    void status(const std::string& kind,const std::string& detail) {
        emit(list({"ok","0","event",kind,"message",detail}));
    }
    std::vector<std::string> events(bool& uncertain) {
        std::set<std::string> changed;
        alignas(inotify_event) char buffer[65536];
        while (true) {
            const auto size=read(notifications.fd,buffer,sizeof(buffer));
            if (size<0) {if (errno==EAGAIN || errno==EWOULDBLOCK) {break;}if (errno==EINTR) {continue;}throw std::runtime_error("Catalog notification read failed");}
            if (size==0) {break;}
            for (size_t offset=0;offset<static_cast<size_t>(size);) {
                const auto* event=reinterpret_cast<const inotify_event*>(buffer+offset);
                offset+=sizeof(inotify_event)+event->len;
                if (event->mask&IN_Q_OVERFLOW) {uncertain=true;continue;}
                if ((event->mask&IN_IGNORED) && expectedIgnored.erase(event->wd)) {continue;}
                const auto found=watches.find(event->wd);
                if (found==watches.end()) {uncertain=true;continue;}
                const auto directory=found->second;
                if (event->mask&(IN_IGNORED|IN_DELETE_SELF|IN_MOVE_SELF|IN_UNMOUNT)) {watched.erase(directory);watchIdentities.erase(directory);watches.erase(found);uncertain=true;}
                const fs::path path=event->len ? fs::path(directory)/event->name : fs::path(directory);
                if (path==registry || path==registry.parent_path()) {registryGeneration.reset();}
                if (path.parent_path()==session/"metadata/.dataset_transactions") {
                    const auto name=path.filename().string();
                    if (name.rfind("txn-",0)==0) {registryGeneration.reset();}
                    // Removing a private stage does not change the projection.
                    // Wake the original lease-backed capture once so it can
                    // qualify a new generation after an ordinary Abort.
                    if (!registryGeneration && name.rfind("stage-",0)==0 &&
                        (event->mask&(IN_DELETE|IN_MOVED_FROM))) {
                        registryReadmissionRequested=true;
                    }
                }
                if (changed.size()<4096) {changed.insert(path.string());}else {uncertain=true;}
                // Transaction journals are transient children of the watched
                // authority directory. Their ordinary removal is not a lost
                // stable watch and must not force a whole-catalog resync.
                if ((event->mask&IN_ISDIR) && (event->mask&(IN_CREATE|IN_MOVED_TO)) &&
                    fs::path(directory)!=session/"metadata/.dataset_transactions") {watch(path);}
            }
        }
        if (uncertain) {registryGeneration.reset();}
        return {changed.begin(),changed.end()};
    }
    std::vector<std::string> relevant(const std::vector<std::string>& paths) {
        if (paths.empty()) {return {};}
        call(t,{"::GX::CatalogProjectionWorker::relevant",list(paths)});
        int count=0;Tcl_Obj** values=nullptr;
        if (Tcl_ListObjGetElements(t,Tcl_GetObjResult(t),&count,&values)!=TCL_OK) {throw std::runtime_error("Invalid catalog event projection");}
        std::vector<std::string> result;
        for (int i=0;i<count;++i) {result.emplace_back(Tcl_GetString(values[i]));}
        return result;
    }
    std::string field(const std::string& dictionary,const std::string& key) {
        Object object(text(dictionary)),name(text(key));Tcl_Obj* value=nullptr;
        if (Tcl_DictObjGet(t,object.p,name.p,&value)!=TCL_OK || !value) {throw std::runtime_error("Incomplete SourceWatch request");}
        return Tcl_GetString(value);
    }
    void sourceError(const std::string& context,const std::string& kind,const std::string& detail) {
        call(t,{"::GX::CatalogProjectionWorker::sourceWatchEnvelope",list({"event","source_watch_error","schema","gxtxt.dataset_source_watch.v1",
            "request_id",field(context,"request_id"),"nonce",field(context,"nonce"),"native_instance",nativeInstance,
            "status",kind,"error",detail.substr(0,2048)})});
        emit(list({"ok","1","payload",Tcl_GetStringResult(t)}));
    }
    void sourceCapture(const std::string& context,std::set<std::string>& deferred,bool& deferredFull) {
        Tcl_SetVar(t,"errorCode","NONE",TCL_GLOBAL_ONLY);
        try {
            if (!same(incarnation,identity(session))) {registryGeneration.reset();sourceError(context,"uncertain","SourceWatch Session incarnation changed");return;}
            const auto root=session/"metadata/.dataset_transactions";
            if (fs::is_symlink(root) || !fs::is_directory(root) || fs::canonical(root).parent_path()!=session/"metadata") {
                registryGeneration.reset();deferredFull=true;
                sourceError(context,"needs_recovery","Original Dataset Authority initialization or recovery is required");return;
            }
            Descriptor lock(open((root/"authority.lock").c_str(),O_RDONLY|O_CLOEXEC|O_NOFOLLOW));
            struct stat held{},named{};
            if (lock.fd<0 || fstat(lock.fd,&held)!=0 || !S_ISREG(held.st_mode)) {
                registryGeneration.reset();deferredFull=true;
                lock.release();sourceError(context,"needs_recovery","Original Dataset Authority lock is unavailable");return;
            }
            if (flock(lock.fd,LOCK_SH|LOCK_NB)!=0) {
                const int failure=errno;lock.release();
                const bool busy=failure==EAGAIN || failure==EWOULDBLOCK;
                registryGeneration.reset();
                // A refused source read has no snapshot to publish. Registry
                // and metadata events still schedule their own Catalog update.
                if (!busy) {deferredFull=true;}
                sourceError(context,busy?"busy":"unavailable","SourceWatch could not acquire its original read lease");return;
            }
            bool staging=false;
            for (const auto& item:fs::directory_iterator(root)) {
                const auto name=item.path().filename().string();
                if (name.rfind("txn-",0)==0) {
                    registryGeneration.reset();deferredFull=true;
                    lock.release();sourceError(context,"needs_recovery","Original Dataset transaction recovery is pending");return;
                }
                staging=staging || name.rfind("stage-",0)==0;
            }
            // Retain every drained projection hint. Completed transaction-marker
            // events do not invalidate a new full current-byte read under SH.
            bool beforeUncertain=false;
            const auto before=events(beforeUncertain);const auto projectedBefore=relevant(before);
            deferred.insert(projectedBefore.begin(),projectedBefore.end());deferredFull=deferredFull||beforeUncertain;
            if (beforeUncertain) {lock.release();sourceError(context,"uncertain","Notification continuity was lost before SourceWatch capture");return;}
            const bool candidate=registryGeneration.has_value();
            RegistryLease byteLease(registry,candidate && !staging && !deferredFull && registryCoverage());
            const auto startingStamp=byteLease.stamp();
            const bool indexed=startingStamp && registryGeneration &&
                sameRegistry(*startingStamp,*registryGeneration) && registryMemoryAllowed(*startingStamp);
            if (!indexed) {
                byteLease.release();
                if (candidate) {registryGeneration.reset();deferredFull=true;}
            }
            call(t,{"::GX::CatalogProjectionWorker::sourceWatchPrepare",field(context,"ids"),indexed?"1":"0"});
            int count=0;Tcl_Obj** values=nullptr;
            if (Tcl_ListObjGetElements(t,Tcl_GetObjResult(t),&count,&values)!=TCL_OK) {throw std::runtime_error("Invalid SourceWatch directory list");}
            for (int i=0;i<count;++i) {watch(Tcl_GetString(values[i]));}
            call(t,{"::GX::CatalogProjectionWorker::sourceWatchCapture"});
            Object result(Tcl_DuplicateObj(Tcl_GetObjResult(t)));
            bool afterUncertain=false;const auto after=events(afterUncertain);const auto projectedAfter=relevant(after);
            deferred.insert(projectedAfter.begin(),projectedAfter.end());deferredFull=deferredFull||afterUncertain;
            call(t,{"::GX::CatalogProjectionWorker::sourceWatchRelevant",list(after)});
            const bool changed=std::string(Tcl_GetStringResult(t))!="0";
            const auto endingStamp=byteLease.stamp();
            const bool indexCurrent=!indexed || (endingStamp && registryGeneration && registryCoverage() &&
                sameRegistry(*startingStamp,*endingStamp) && sameRegistry(*endingStamp,*registryGeneration));
            byteLease.release();
            if (stat((root/"authority.lock").c_str(),&named)!=0 || held.st_dev!=named.st_dev || held.st_ino!=named.st_ino ||
                !same(incarnation,identity(session)) || afterUncertain || changed || !indexCurrent) {
                registryGeneration.reset();deferredFull=true;
                lock.release();sourceError(context,"uncertain","SourceWatch resources or original lease incarnation changed during capture");return;
            }
            // A source capture has no authority after this point. Never block a
            // canonical writer while constructing frames or waiting on pipes.
            lock.release();
            const auto envelope=list({"request_id",field(context,"request_id"),"nonce",field(context,"nonce"),
                "native_instance",nativeInstance,"session",session.string(),"session_identity",
                list({"dev",std::to_string(incarnation.device),"ino",std::to_string(incarnation.inode)}),
                "watch_generation",std::to_string(++sourceGeneration),"registry_indexed",indexed?"1":"0",
                "registry_admission",indexed?std::to_string(registryAdmission):"0"});
            call(t,{"::GX::CatalogProjectionWorker::sourceWatchFrames",envelope,Tcl_GetString(result.p)});
            if (Tcl_ListObjGetElements(t,Tcl_GetObjResult(t),&count,&values)!=TCL_OK) {throw std::runtime_error("Invalid SourceWatch frame list");}
            for (int i=0;i<count;++i) {emit(list({"ok","1","payload",Tcl_GetString(values[i])}));}
        } catch (const std::exception& failure) {
            // The requested read is independent of the Browser projection.
            // Owner refusals terminate this request, never invent an empty row.
            std::string kind="unavailable";
            Tcl_Obj* errorCode=Tcl_GetVar2Ex(t,"errorCode",nullptr,TCL_GLOBAL_ONLY);
            if (errorCode) {
                int size=0;Tcl_Obj** words=nullptr;
                if (Tcl_ListObjGetElements(t,errorCode,&size,&words)==TCL_OK && size==2 && std::string(Tcl_GetString(words[0]))=="SOURCEWATCH") {
                    const std::string candidate=Tcl_GetString(words[1]);
                    if (candidate=="unsupported" || candidate=="unavailable") {kind=candidate;}
                }
            }
            sourceError(context,kind,failure.what());
        }
    }
    Capture capture(std::vector<std::string> dirty,bool full) {
        if (!same(incarnation,identity(session))) {throw std::runtime_error("Catalog Session incarnation changed; reopen the Session");}
        const auto root=session/"metadata/.dataset_transactions";
        if (fs::is_symlink(root) || !fs::is_directory(root) || fs::canonical(root).parent_path()!=session/"metadata") {
            status("needs_recovery","Dataset authority directory requires initialization or recovery");return Capture::uncertain;
        }
        Descriptor lock(open((root/"authority.lock").c_str(),O_RDONLY|O_CLOEXEC|O_NOFOLLOW));
        if (lock.fd<0) {status("needs_recovery","Dataset authority must initialize or recover this Session");return Capture::uncertain;}
        struct stat held{},named{};
        if (fstat(lock.fd,&held)!=0 || !S_ISREG(held.st_mode)) {throw std::runtime_error("Invalid Dataset authority lock");}
        if (flock(lock.fd,LOCK_SH|LOCK_NB)!=0) {
            if (errno!=EWOULDBLOCK && errno!=EAGAIN) {throw std::runtime_error("Cannot acquire read-only Dataset authority lock");}
            registryGeneration.reset();
            lock.release();
            if (!busyReported) {status("busy","Waiting for the current Dataset commit");busyReported=true;}
            return Capture::busy;
        }
        size_t staging=0;
        for (const auto& item:fs::directory_iterator(root)) {
            const auto name=item.path().filename().string();
            if (name.rfind("txn-",0)==0) {
                registryGeneration.reset();
                lock.release();status("needs_recovery","Dataset transaction recovery is pending");return Capture::uncertain;
            }
            // Private staging is not a committed Dataset resource. Serve the
            // committed projection without reclaiming or misclassifying live
            // producers; original authority/recovery checks still run at use.
            if (name.rfind("stage-",0)==0) {++staging;}
        }
        bool beforeUncertain=false;
        auto before=relevant(events(beforeUncertain));dirty.insert(dirty.end(),before.begin(),before.end());full=full||beforeUncertain;
        RegistryLease byteLease(registry,staging==0 && registryCoverage());
        auto startingStamp=byteLease.stamp();
        if (startingStamp && !registryMemoryAllowed(*startingStamp)) {
            byteLease.release();
            startingStamp.reset();
        }
        if (!startingStamp || (registryGeneration && !sameRegistry(*registryGeneration,*startingStamp))) {registryGeneration.reset();}
        const bool refreshRegistry=startingStamp && !registryGeneration;
        full=full||refreshRegistry;
        call(t,{"::GX::CatalogProjectionWorker::prepare",list(dirty),full?"1":"0",hostRevision});
        int count=0;Tcl_Obj** values=nullptr;
        if (Tcl_ListObjGetElements(t,Tcl_GetObjResult(t),&count,&values)!=TCL_OK) {throw std::runtime_error("Invalid catalog watch list");}
        for (int i=0;i<count;++i) {watch(Tcl_GetString(values[i]));}
        call(t,{"::GX::CatalogProjectionWorker::capture",list(dirty),full?"1":"0",hostRevision});
        Object result(Tcl_DuplicateObj(Tcl_GetObjResult(t)));
        Object stagingKey(text("private_staging_entries"));
        if (Tcl_DictObjPut(t,result.p,stagingKey.p,Tcl_NewWideIntObj(static_cast<Tcl_WideInt>(staging)))!=TCL_OK) {throw std::runtime_error("Invalid catalog capture record");}
        bool uncertain=false;const auto after=relevant(events(uncertain));
        const auto endingStamp=byteLease.stamp();
        byteLease.release();
        if (stat((root/"authority.lock").c_str(),&named)!=0 || held.st_dev!=named.st_dev || held.st_ino!=named.st_ino || !same(incarnation,identity(session))) {
            registryGeneration.reset();
            lock.release();status("uncertain","Dataset authority or Session incarnation changed during capture");return Capture::uncertain;
        }
        if (uncertain || !after.empty()) {
            // The Tcl projection is disposable. A subsequent forced capture
            // rereads original owners before any interrupted result is sent.
            registryGeneration.reset();
            lock.release();status("uncertain","Filesystem changed during catalog capture");return Capture::uncertain;
        }
        if (startingStamp && endingStamp && sameRegistry(*startingStamp,*endingStamp) && registryCoverage()) {
            if (full || !registryGeneration) {++registryAdmission;}
            registryGeneration=endingStamp;
        } else {
            registryGeneration.reset();
        }
        // Never retain a scientific read lease while encoding or sending UI
        // frames: pipe/FIFO backpressure must not block a writer in Tk.
        lock.release();busyReported=false;
        call(t,{"::GX::CatalogProjectionWorker::frames",Tcl_GetString(result.p)});
        if (Tcl_ListObjGetElements(t,Tcl_GetObjResult(t),&count,&values)!=TCL_OK) {throw std::runtime_error("Invalid catalog frame list");}
        for (int i=0;i<count;++i) {emit(list({"ok","1","payload",Tcl_GetString(values[i])}));}
        return Capture::complete;
    }
    void run() {
        call(t,{"::GX::CatalogProjectionWorker::sourceWatchEnvelope",list({"event","ready","source_watch_schema","gxtxt.dataset_source_watch.v1","native_instance",nativeInstance,
            "session",session.string(),"session_identity",list({"dev",std::to_string(incarnation.device),"ino",std::to_string(incarnation.inode)})})});
        emit(list({"ok","1","payload",Tcl_GetStringResult(t)}));
        bool initial=true;
        bool retry=false,deferredFull=false;
        std::set<std::string> deferred;
        while (true) {
            pollfd fds[2]={{STDIN_FILENO,POLLIN,0},{notifications.fd,POLLIN,0}};
            if (poll(fds,2,retry?100:registryReadmissionRequested?0:-1)<0) {if (errno==EINTR) {continue;}throw std::runtime_error("Catalog event wait failed");}
            bool requested=false,full=initial||deferredFull;
            if (fds[0].revents&(POLLIN|POLLHUP)) {
                char buffer[4096];const auto size=read(STDIN_FILENO,buffer,sizeof(buffer));
                if (size<=0) {return;}
                input.append(buffer,static_cast<size_t>(size));
                if (input.size()>32768) {throw std::runtime_error("Catalog control input exceeds32KiB");}
                size_t newline;
                while ((newline=input.find('\n'))!=std::string::npos) {
                    const auto frame=input.substr(0,newline);input.erase(0,newline+1);
                    Object request(text(frame));Tcl_Obj* op=nullptr;Tcl_Obj* revision=nullptr;
                    Object opKey(text("operation"));Object revisionKey(text("host_revision"));
                    if (Tcl_DictObjGet(t,request.p,opKey.p,&op)!=TCL_OK || !op || Tcl_DictObjGet(t,request.p,revisionKey.p,&revision)!=TCL_OK || !revision) {throw std::runtime_error("Invalid catalog control request");}
                    const std::string operation=Tcl_GetString(op);
                    if (operation.rfind("source_watch_",0)==0) {
                        call(t,{"::GX::CatalogProjectionWorker::sourceWatchControl",frame,nativeInstance});
                        const std::string captureRequest=Tcl_GetStringResult(t);
                        if (!captureRequest.empty()) {sourceCapture(captureRequest,deferred,deferredFull);full=full||deferredFull;}
                        continue;
                    }
                    if (operation=="close") {return;}
                    if (operation=="ack") {
                        Object key(text("generation"));Tcl_Obj* generation=nullptr;
                        if (Tcl_DictObjGet(t,request.p,key.p,&generation)!=TCL_OK || !generation) {throw std::runtime_error("Catalog acknowledgment needs a generation");}
                        call(t,{"::GX::CatalogProjectionWorker::acknowledge",Tcl_GetString(generation)});
                        Tcl_WideInt context=0;
                        if (Tcl_GetWideIntFromObj(t,revision,&context)!=TCL_OK || context<0) {throw std::runtime_error("Invalid catalog host revision");}
                        hostRevision=Tcl_GetString(revision);
                        emit(list({"ok","1","event","acknowledged","generation",Tcl_GetString(generation)}));
                        continue;
                    }
                    if (operation!="refresh" && operation!="resync") {throw std::runtime_error("Unknown catalog control operation");}
                    if (operation=="resync") {registryGeneration.reset();}
                    hostRevision=Tcl_GetString(revision);requested=true;full=full||operation=="resync";
                }
            }
            bool uncertain=false;auto dirty=relevant(events(uncertain));full=full||uncertain;
            deferred.insert(dirty.begin(),dirty.end());
            if (deferred.size()>4096) {deferred.clear();full=true;}
            const bool readmit=registryReadmissionRequested;
            registryReadmissionRequested=false;
            if (requested || full || !deferred.empty() || retry || readmit) {
                const auto result=capture({deferred.begin(),deferred.end()},full);
                if (result==Capture::complete) {initial=false;retry=false;deferredFull=false;deferred.clear();}
                else if (result==Capture::busy) {retry=true;deferredFull=full;}
                else {retry=false;deferredFull=true;deferred.clear();}
            }
        }
    }
};
}
int main(int argc,char** argv) {
    if (argc!=3) {std::cerr<<"Catalog worker requires matching framework and Session roots\n";return 2;}
    Tcl_FindExecutable(argv[0]);Tcl_Interp* t=Tcl_CreateInterp();
    try {
        if (Tcl_Init(t)!=TCL_OK) {throw std::runtime_error(Tcl_GetStringResult(t));}
        const fs::path framework=fs::canonical(argv[1]);
        call(t,{"source",(framework/"core/tcl/dataset_catalog_worker_v1.tcl").string()});
        Tcl_CreateObjCommand(t, "::GX::CatalogProjectionWorker::digestBytes", digestBytes, nullptr, nullptr);
        call(t,{"::GX::CatalogProjectionWorker::initialize",framework.string(),fs::canonical(argv[2]).string()});
        Worker worker(t,argv[2]);worker.run();Tcl_DeleteInterp(t);return 0;
    } catch (const std::exception& error) {
        std::cout<<list({"ok","0","event","failed","message",error.what()})<<'\n'<<std::flush;
        Tcl_DeleteInterp(t);return 1;
    }
}
