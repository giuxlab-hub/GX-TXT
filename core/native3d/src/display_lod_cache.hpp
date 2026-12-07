// SPDX-License-Identifier: GPL-3.0-only
#ifndef GX3DE_DISPLAY_LOD_CACHE_HPP
#define GX3DE_DISPLAY_LOD_CACHE_HPP

#include "mesh_prep_backend.hpp"
#include <cstddef>
#include <cstdint>
#include <iterator>
#include <list>
#include <map>
#include <memory>
#include <mutex>
#include <utility>
#include <string>
#include <thread>
#include <tuple>
#include <variant>

namespace gx3de_backend {

class DisplayLodCache {
public:
    using Mesh = std::shared_ptr<const MeshData>;

    Mesh find(const std::shared_ptr<const void>& source, uint32_t level) {
        std::lock_guard<std::mutex> guard(mutex_);
        return find_locked(key(source, level));
    }

    Mesh remember(const std::shared_ptr<const void>& source,uint32_t level,Mesh mesh) {
        const auto cache_key=key(source,level);
        std::lock_guard<std::mutex> guard(mutex_);
        if(auto existing=find_locked(cache_key))return existing;
        insert_locked(cache_key,source,mesh,{});
        return mesh;
    }

    struct Import {
        Mesh mesh;
        std::string geometry_fingerprint;
    };

    Import find_import(const std::string& identity) {
        std::lock_guard<std::mutex> guard(mutex_);
        const auto found=index_.find(identity);
        if(found==index_.end())return {};
        entries_.splice(entries_.begin(),entries_,found->second);
        return {found->second->mesh,found->second->fingerprint};
    }

    void remember_import(const std::string& identity,Mesh mesh,const std::string& fingerprint) {
        std::lock_guard<std::mutex> guard(mutex_);
        const auto found=index_.find(identity);
        if(found!=index_.end()){
            entries_.splice(entries_.begin(),entries_,found->second);
            return;
        }
        insert_locked(identity,{},std::move(mesh),fingerprint);
    }

    std::shared_ptr<const void> find_presentation(const Mesh& source,bool smooth) {
        std::lock_guard<std::mutex> guard(mutex_);
        const auto found=index_.find(presentation_key(source,smooth));
        if(found==index_.end())return {};
        const auto entry=found->second;
        if(entry->source.expired()){
            erase_locked(entry);
            return {};
        }
        entries_.splice(entries_.begin(),entries_,entry);
        return entry->presentation;
    }

    void remember_presentation(const Mesh& source,bool smooth,
                               std::shared_ptr<const void> presentation,uint64_t payload_bytes) {
        const auto cache_key=presentation_key(source,smooth);
        std::lock_guard<std::mutex> guard(mutex_);
        if(index_.find(cache_key)!=index_.end())return;
        if(payload_bytes>UINT64_MAX-sizeof(Entry))return;
        insert_locked({cache_key,source,{}, {},std::move(presentation),sizeof(Entry)+payload_bytes});
    }

    void configure(uint64_t entries, uint64_t bytes) {
        std::lock_guard<std::mutex> guard(mutex_);
        max_entries_ = entries;
        max_bytes_ = bytes;
        evict_locked();
    }

private:
    // VTK CPU data can contain mutable traversal and range caches. Sharing it
    // is limited to the owning render thread, including across its targets.
    using PresentationKey=std::tuple<uintptr_t,std::thread::id,bool>;
    using Key=std::variant<std::pair<uintptr_t,uint32_t>,std::string,PresentationKey>;
    struct Entry {
        Key key;
        std::weak_ptr<const void> source;
        Mesh mesh;
        std::string fingerprint;
        std::shared_ptr<const void> presentation;
        uint64_t bytes;
    };
    using Entries = std::list<Entry>;
    using Index = std::map<Key, Entries::iterator>;

    static Key key(const std::shared_ptr<const void>& source, uint32_t level) {
        return std::make_pair(reinterpret_cast<uintptr_t>(source.get()),level);
    }

    static Key presentation_key(const Mesh& source,bool smooth) {
        return PresentationKey{reinterpret_cast<uintptr_t>(source.get()),std::this_thread::get_id(),smooth};
    }

    Mesh find_locked(const Key& cache_key) {
        const auto found = index_.find(cache_key);
        if (found == index_.end()) return {};
        const auto entry = found->second;
        if (entry->source.expired()) {
            // An allocator can reuse the address after the source is destroyed.
            erase_locked(entry);
            return {};
        }
        entries_.splice(entries_.begin(), entries_, entry);
        return entry->mesh;
    }

    void insert_locked(const Key& cache_key,const std::weak_ptr<const void>& source,
                       Mesh mesh,const std::string& fingerprint) {
        const auto* identity=std::get_if<std::string>(&cache_key);
        const uint64_t bytes=sizeof(Entry)+sizeof(MeshData)+fingerprint.size()+
            (identity?2*identity->size():0)+
            mesh->vertices.capacity()*sizeof(gx3de_vec3)+
            mesh->triangles.capacity()*sizeof(uint32_t);
        insert_locked({cache_key,source,std::move(mesh),fingerprint,{},bytes});
    }

    void insert_locked(Entry entry) {
        if((max_bytes_&&entry.bytes>max_bytes_)||entry.bytes>UINT64_MAX-bytes_)return;
        entries_.push_front(std::move(entry));
        try {
            index_.emplace(entries_.front().key,entries_.begin());
        } catch(...) {
            entries_.pop_front();
            throw;
        }
        bytes_+=entries_.front().bytes;
        evict_locked();
    }

    void erase_locked(Entries::iterator entry) {
        bytes_ -= entry->bytes;
        index_.erase(entry->key);
        entries_.erase(entry);
    }

    void evict_locked() {
        while ((max_entries_ && entries_.size() > max_entries_) ||
               (max_bytes_ && bytes_ > max_bytes_)) {
            erase_locked(std::prev(entries_.end()));
        }
    }

    std::mutex mutex_;
    Entries entries_;
    Index index_;
    uint64_t bytes_ = 0;
    uint64_t max_entries_ = 4096;
    uint64_t max_bytes_ = 4ull * 1024 * 1024 * 1024;
};

} // namespace gx3de_backend

#endif
