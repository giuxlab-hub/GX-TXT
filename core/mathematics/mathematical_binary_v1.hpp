// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once
#include "../workspace/workspace_json_v1.hpp"
#include <openssl/evp.h>
#include <algorithm>
#include <array>
#include <cstdint>
#include <string>
#include <string_view>

namespace gx::mathematics::v1 {
// This is a bounded byte transport, not mathematical admission. The original
// Dataset/Resource owners and installed model/notation validators must admit
// source rights and semantics before publication, evaluation or rendering.
using workspace::v1::Value;
using workspace::v1::Kind;
using workspace::v1::Error;
inline constexpr std::size_t carrier_header_bytes=64;
inline constexpr std::size_t carrier_payload_limit=16777216;
inline constexpr std::size_t carrier_entry_limit=131072;
inline constexpr std::size_t carrier_string_limit=1048576;
inline constexpr std::array<unsigned char,8> carrier_magic={'G','X','M','F',13,10,26,10};

[[noreturn]] inline void carrier_error(const char* code,const char* message){throw Error(code,message);}

inline std::array<unsigned char,32> carrier_digest(std::string_view bytes){
    std::array<unsigned char,32> digest{};unsigned length=0;
    if(EVP_Digest(bytes.data(),bytes.size(),digest.data(),&length,EVP_sha256(),nullptr)!=1||length!=digest.size())
        carrier_error("MATHEMATICAL_CARRIER_HASH","Cannot calculate mathematical carrier SHA256");
    return digest;
}
inline void canonical_prepare(Value& value){
    if(value.kind==Kind::real||value.kind==Kind::resource)
        carrier_error("MATHEMATICAL_CARRIER_TYPE","Scientific numbers require exact tagged values; raw JSON real/resource kinds are not a mathematical carrier");
    if(value.kind==Kind::object){
        value.field_order.clear();
        for(auto& entry:value.fields){value.field_order.push_back(entry.first);canonical_prepare(entry.second);}
        // Valid UTF-8 unsigned-byte order equals Unicode scalar order. State
        // that order explicitly instead of depending on signed char behavior.
        std::sort(value.field_order.begin(),value.field_order.end(),[](const auto& a,const auto& b){
            return std::lexicographical_compare(a.begin(),a.end(),b.begin(),b.end(),[](char x,char y){return static_cast<unsigned char>(x)<static_cast<unsigned char>(y);});
        });
    }else if(value.kind==Kind::array){for(auto& child:value.elements)canonical_prepare(child);}
}
inline std::string mathematical_json_canonical(std::string_view json){
    auto value=workspace::v1::json_detail::Reader(json,carrier_entry_limit,carrier_string_limit).read();
    if(value.kind!=Kind::object)carrier_error("MATHEMATICAL_CARRIER_ROOT","Mathematical carrier payload must be a JSON object");
    canonical_prepare(value);
    return workspace::v1::workspace_json_encode(value);
}
inline std::string mathematical_json_sha256(std::string_view json){
    auto digest=carrier_digest(mathematical_json_canonical(json));
    static constexpr char hex[]="0123456789abcdef";std::string result;result.reserve(64);
    for(auto byte:digest){result+=hex[byte>>4];result+=hex[byte&15];}
    return result;
}
inline std::uint64_t carrier_unsigned(std::string_view bytes,std::size_t offset,unsigned count){
    std::uint64_t result=0;for(unsigned n=0;n<count;++n)result|=std::uint64_t(static_cast<unsigned char>(bytes[offset+n]))<<(8*n);
    return result;
}
inline void carrier_put_unsigned(std::string& bytes,std::size_t offset,unsigned count,std::uint64_t value){
    for(unsigned n=0;n<count;++n)bytes[offset+n]=static_cast<char>((value>>(8*n))&255);
}
inline std::string mathematical_carrier_encode(std::string_view json){
    auto payload=mathematical_json_canonical(json);auto digest=carrier_digest(payload);
    std::string result(carrier_header_bytes,'\0');
    std::copy(carrier_magic.begin(),carrier_magic.end(),result.begin());
    carrier_put_unsigned(result,8,2,1);carrier_put_unsigned(result,12,4,carrier_header_bytes);
    carrier_put_unsigned(result,16,8,payload.size());
    std::copy(digest.begin(),digest.end(),result.begin()+24);result+=payload;
    return result;
}
inline std::string mathematical_carrier_decode(std::string_view bytes){
    if(bytes.size()<carrier_header_bytes||bytes.size()>carrier_header_bytes+carrier_payload_limit)
        carrier_error("MATHEMATICAL_CARRIER_SIZE","Mathematical carrier size is outside the bounded format");
    for(std::size_t n=0;n<carrier_magic.size();++n)if(static_cast<unsigned char>(bytes[n])!=carrier_magic[n])
        carrier_error("MATHEMATICAL_CARRIER_MAGIC","Unrecognized mathematical carrier signature");
    if(carrier_unsigned(bytes,8,2)!=1||carrier_unsigned(bytes,10,2)!=0||carrier_unsigned(bytes,12,4)!=carrier_header_bytes)
        carrier_error("MATHEMATICAL_CARRIER_HEADER","Unsupported mathematical carrier version, flags or header length");
    for(std::size_t n=56;n<carrier_header_bytes;++n)if(bytes[n]!=0)
        carrier_error("MATHEMATICAL_CARRIER_HEADER","Mathematical carrier reserved header bytes must be zero");
    auto length=carrier_unsigned(bytes,16,8);
    if(length>carrier_payload_limit||bytes.size()!=carrier_header_bytes+length)
        carrier_error("MATHEMATICAL_CARRIER_SIZE","Mathematical carrier payload length differs from its bounded header");
    auto payload=bytes.substr(carrier_header_bytes);auto digest=carrier_digest(payload);
    for(std::size_t n=0;n<digest.size();++n)if(static_cast<unsigned char>(bytes[24+n])!=digest[n])
        carrier_error("MATHEMATICAL_CARRIER_HASH","Mathematical carrier payload digest differs");
    auto canonical=mathematical_json_canonical(payload);
    if(canonical!=payload)carrier_error("MATHEMATICAL_CARRIER_CANONICAL","Imported mathematical carrier payload is not canonical");
    return canonical;
}
}
