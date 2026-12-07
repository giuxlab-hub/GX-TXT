// SPDX-License-Identifier: GPL-3.0-or-later
// Owning-thread transport only. The native Store/worker contains no Tcl objects.
#include "workspace_v1.hpp"
#include "workspace_json_v1.hpp"
#include "../mathematics/mathematical_binary_v1.hpp"
#include <tcl.h>
#include <cmath>
#include <charconv>
#include <map>
#include <memory>
#include <string>

namespace {
using namespace gx::workspace::v1;
std::string string(Tcl_Obj* o){
    // Tcl's internal UTF representation is not the external UTF-8 contract
    // (notably embedded NUL and supplementary characters). Normalize only
    // this encoding boundary; scientific text content remains unchanged.
    int n=0;const char* p=Tcl_GetStringFromObj(o,&n);Tcl_DString bytes;Tcl_DStringInit(&bytes);
    auto encoding=Tcl_GetEncoding(nullptr,"utf-8");Tcl_UtfToExternalDString(encoding,p,n,&bytes);
    std::string out(Tcl_DStringValue(&bytes),static_cast<std::size_t>(Tcl_DStringLength(&bytes)));Tcl_DStringFree(&bytes);Tcl_FreeEncoding(encoding);return out;
}
std::string_view mathematical_bytes(Tcl_Obj* object,std::size_t maximum){
    // A trusted Resource/host caller supplies already bounded UTF-8/binary
    // bytes. Do not coerce arbitrary Tcl strings/lists before checking size.
    if(!object->typePtr||object->typePtr!=Tcl_GetObjType("bytearray"))
        throw Error("MATHEMATICAL_CARRIER_TYPE","Expected an existing bytearray containing UTF-8 JSON or mathematical carrier bytes");
    int length=0;const auto* bytes=Tcl_GetByteArrayFromObj(object,&length);
    if(length<0||static_cast<std::size_t>(length)>maximum)
        throw Error("MATHEMATICAL_CARRIER_SIZE","Mathematical transport input exceeds its bounded size");
    return {reinterpret_cast<const char*>(bytes),static_cast<std::size_t>(length)};
}
void set_text(Tcl_Obj* o,const std::string& s){
    Tcl_DString bytes;Tcl_DStringInit(&bytes);auto encoding=Tcl_GetEncoding(nullptr,"utf-8");
    Tcl_ExternalToUtfDString(encoding,s.data(),static_cast<int>(s.size()),&bytes);
    Tcl_SetStringObj(o,Tcl_DStringValue(&bytes),Tcl_DStringLength(&bytes));Tcl_DStringFree(&bytes);Tcl_FreeEncoding(encoding);
}
Tcl_Obj* text(const std::string& s){auto* result=Tcl_NewObj();set_text(result,s);return result;}
void check(int result,Tcl_Interp* i){if(result!=TCL_OK)throw Error("TRANSPORT",string(Tcl_GetObjResult(i)));}
struct Ref {Tcl_Obj* p;explicit Ref(Tcl_Obj* v):p(v){Tcl_IncrRefCount(p);}~Ref(){Tcl_DecrRefCount(p);}operator Tcl_Obj*()const{return p;}};
void put(Tcl_Interp* i,Tcl_Obj* d,const char* key,Tcl_Obj* v){Ref k(Tcl_NewStringObj(key,-1));check(Tcl_DictObjPut(i,d,k,v),i);}
void put(Tcl_Interp* i,Tcl_Obj* d,const char* k,const std::string& v){put(i,d,k,text(v));}
void number(Tcl_Interp* i,Tcl_Obj* d,const char* k,std::uint64_t v){put(i,d,k,Tcl_NewWideIntObj(static_cast<Tcl_WideInt>(v)));}
Kind kind(const std::string& s){if(s=="null")return Kind::null;if(s=="text")return Kind::text;if(s=="bool")return Kind::boolean;if(s=="int")return Kind::integer;if(s=="real")return Kind::real;if(s=="object")return Kind::object;if(s=="array")return Kind::array;if(s=="resource")return Kind::resource;throw Error("TYPE","Unknown Workspace type '"+s+"'");}
bool typed_equivalent(const Value& a,const Value& b){
    if(a.kind!=b.kind||a.field_order!=b.field_order||a.fields.size()!=b.fields.size()||a.elements.size()!=b.elements.size())return false;
    if(a.kind==Kind::text&&a.text!=b.text)return false;
    if((a.kind==Kind::integer||a.kind==Kind::boolean)&&a.integer!=b.integer)return false;
    if(a.kind==Kind::real&&(a.real!=b.real||std::signbit(a.real)!=std::signbit(b.real)))return false;
    for(const auto& [key,value]:a.fields){auto found=b.fields.find(key);if(found==b.fields.end()||!typed_equivalent(value,found->second))return false;}
    for(std::size_t i=0;i<a.elements.size();++i)if(!typed_equivalent(a.elements[i],b.elements[i]))return false;
    return true;
}
const char* kind(Kind k){switch(k){case Kind::null:return "null";case Kind::text:return "text";case Kind::boolean:return "bool";case Kind::integer:return "int";case Kind::real:return "real";case Kind::object:return "object";case Kind::array:return "array";case Kind::resource:return "resource";}throw Error("TYPE","Invalid Workspace type");}
Value decode(Tcl_Interp* i,Tcl_Obj* o,unsigned depth=0,std::size_t* count=nullptr){
    std::size_t local=0;if(!count)count=&local;if(depth>64||++*count>262144)throw Error("LIMIT","Workspace transport graph exceeds bound");
    int size;Tcl_Obj** fields;check(Tcl_ListObjGetElements(i,o,&size,&fields),i);if(size!=2)throw Error("TYPE","A typed Workspace value is exactly {kind value}");
    Value v;v.kind=kind(string(fields[0]));auto data=fields[1];
    switch(v.kind){
    case Kind::null:if(!string(data).empty())throw Error("TYPE","Null value must be empty");break;
    case Kind::text:v.text=string(data);if(v.text.size()>16777216)throw Error("LIMIT","Workspace scalar exceeds 16 MiB");break;
    case Kind::boolean:{v.text=string(data);int n;check(Tcl_GetBooleanFromObj(i,data,&n),i);v.integer=n;break;}
    case Kind::integer:{v.text=string(data);Tcl_WideInt n;check(Tcl_GetWideIntFromObj(i,data,&n),i);v.integer=n;break;}
    case Kind::real:v.text=string(data);check(Tcl_GetDoubleFromObj(i,data,&v.real),i);break;
    case Kind::object:case Kind::resource:{
        Tcl_DictSearch search;Tcl_Obj *key,*value;int done;check(Tcl_DictObjFirst(i,data,&search,&key,&value,&done),i);
        try{for(;!done;Tcl_DictObjNext(&search,&key,&value,&done)){auto k=string(key);v.fields.emplace(k,decode(i,value,depth+1,count));v.field_order.push_back(std::move(k));}}catch(...){Tcl_DictObjDone(&search);throw;}Tcl_DictObjDone(&search);break;
    }
    case Kind::array:{int n;Tcl_Obj** values;check(Tcl_ListObjGetElements(i,data,&n,&values),i);if(n>262144)throw Error("LIMIT","Workspace array exceeds node bound");v.elements.reserve(n);for(int j=0;j<n;++j)v.elements.push_back(decode(i,values[j],depth+1,count));break;}
    }return v;
}
// A coordination intent contains separately bounded old/target records and
// auxiliaries. Ordinary Workspace operations retain their original decoder.
Value decode_transition_intent(Tcl_Interp* i,Tcl_Obj* object){
    int size;Tcl_Obj** parts;check(Tcl_ListObjGetElements(i,object,&size,&parts),i);
    if(size!=2||string(parts[0])!="object")throw Error("TYPE","Transition intent must be a typed object");
    Value result=Value::object();std::size_t total=1;
    Tcl_DictSearch search;Tcl_Obj *key,*value;int done;check(Tcl_DictObjFirst(i,parts[1],&search,&key,&value,&done),i);
    try{for(;!done;Tcl_DictObjNext(&search,&key,&value,&done)){
        auto name=string(key);std::size_t count=0;
        auto child=decode(i,value,1,&count);total+=count;
        if(total>4*262144)throw Error("LIMIT","Transition transport graph exceeds bound");
        result.fields.emplace(name,std::move(child));result.field_order.push_back(std::move(name));
    }}catch(...){Tcl_DictObjDone(&search);throw;}Tcl_DictObjDone(&search);
    return result;
}
Tcl_Obj* encode(Tcl_Interp* i,const Value& v){
    Ref data(Tcl_NewObj());
    bool retain_cached_real=false;
    switch(v.kind){
    case Kind::null:break;case Kind::text:set_text(data,v.text);break;
    case Kind::boolean:
        if(v.text.empty())Tcl_SetBooleanObj(data,v.integer!=0);
        else{set_text(data,v.text);int n;check(Tcl_GetBooleanFromObj(i,data,&n),i);if(n!=v.integer)throw Error("CORRUPT","Boolean scalar spelling differs from its native value");}break;
    case Kind::integer:
        if(v.text.empty())Tcl_SetWideIntObj(data,v.integer);
        else{set_text(data,v.text);Tcl_WideInt n;check(Tcl_GetWideIntFromObj(i,data,&n),i);if(n!=v.integer)throw Error("CORRUPT","Integer scalar spelling differs from its native value");}break;
    case Kind::real:
        if(v.text.empty())Tcl_SetDoubleObj(data,v.real);
        else{
            set_text(data,v.text);double n;check(Tcl_GetDoubleFromObj(i,data,&n),i);
            if(n!=v.real||std::signbit(n)!=std::signbit(v.real)){
                // Tcl can generate a shortest annotation that does not parse
                // back to its cached double. Admit only that exact generated
                // annotation, never a numerical tolerance or arbitrary pair.
                Ref generated(Tcl_NewDoubleObj(v.real));
                if(!std::isfinite(v.real)||string(generated)!=v.text)throw Error("CORRUPT","Real scalar spelling differs from its native value");
                Tcl_SetDoubleObj(data,v.real);retain_cached_real=true;
            }
        }break;
    case Kind::object:case Kind::resource:
        if(v.field_order.empty()){for(const auto& [key,value]:v.fields){Ref k(text(key));check(Tcl_DictObjPut(i,data,k,encode(i,value)),i);}}
        else for(const auto& key:v.field_order){Ref k(text(key));check(Tcl_DictObjPut(i,data,k,encode(i,v.fields.at(key))),i);}
        break;
    case Kind::array:for(const auto& x:v.elements)check(Tcl_ListObjAppendElement(i,data,encode(i,x)),i);break;
    }
    // Tkinter converts numeric internal representations before a client can
    // inspect their original Tcl spelling. Validation above may shimmer data;
    // return a pure string annotation inside this explicitly typed node.
    if(v.kind==Kind::integer||(v.kind==Kind::real&&!retain_cached_real)||v.kind==Kind::boolean){auto annotation=string(data);set_text(data,annotation);}
    Tcl_Obj* fields[]={Tcl_NewStringObj(kind(v.kind),-1),data};return Tcl_NewListObj(2,fields);
}
Tcl_Obj* identity(Tcl_Interp* i,const Identity& id){Tcl_Obj* d=Tcl_NewDictObj();put(i,d,"id",id.id);put(i,d,"workspace_id",id.id);put(i,d,"generation",id.generation);number(i,d,"revision",id.revision);return d;}
Tcl_Obj* receipt(Tcl_Interp* i,const Receipt& r,bool retryable=false){
    Tcl_Obj* d=identity(i,r.identity);put(i,d,"api_id","NATIVE_WORKSPACE_API_v1");number(i,d,"api_version",1);number(i,d,"accepted",r.accepted);number(i,d,"accepted_revision",r.identity.revision);number(i,d,"durable_revision",r.durable_revision);number(i,d,"pending",r.pending);number(i,d,"dirty",r.pending);number(i,d,"failed",r.failed);number(i,d,"retryable",retryable);number(i,d,"queued_bytes",r.queued_bytes);put(i,d,"error",r.error);put(i,d,"status",r.failed?"failed":(r.pending?"pending":"durable"));return d;
}
Tcl_Obj* metadata(Tcl_Interp* i,const Summary& w){Tcl_Obj* d=identity(i,w.identity);put(i,d,"module_id",w.owner);put(i,d,"provider_id",w.provider);put(i,d,"format",w.schema);put(i,d,"format_version",w.schema_version);put(i,d,"name",w.name);put(i,d,"created_at",w.created_at);put(i,d,"updated_at",w.updated_at);put(i,d,"sha256",w.content_sha256);put(i,d,"content_encoding","GXWorkspaceNative.v1");put(i,d,"has_notes",Tcl_NewBooleanObj(w.has_notes));put(i,d,"has_preview",Tcl_NewBooleanObj(w.has_preview));return d;}
std::uint64_t integer(Tcl_Interp* i,Tcl_Obj* value){Tcl_WideInt n;check(Tcl_GetWideIntFromObj(i,value,&n),i);if(n<0)throw Error("TYPE","Expected a nonnegative revision/count");return n;}
struct Context {std::map<std::string,std::unique_ptr<Store>> stores;unsigned serial=0;};
void locator_integer_exact(const Value& value){
    if(value.kind==Kind::integer){
        std::int64_t exact=0;const auto& text=value.text;auto parsed=std::from_chars(text.data(),text.data()+text.size(),exact);
        if(parsed.ec!=std::errc()||parsed.ptr!=text.data()+text.size()||std::to_string(exact)!=text||exact!=value.integer)throw Error("LOCATOR_TYPE","Locator integers require canonical lossless signed64 decimal values");
    }
    for(const auto& child:value.fields)locator_integer_exact(child.second);
    for(const auto& child:value.elements)locator_integer_exact(child);
}
Value locator_decode(Tcl_Interp* i,Tcl_Obj* object){auto value=decode(i,object);locator_integer_exact(value);return value;}
std::uint64_t locator_revision(Tcl_Obj* object){
    auto text=string(object);std::int64_t exact=0;auto parsed=std::from_chars(text.data(),text.data()+text.size(),exact);
    if(parsed.ec!=std::errc()||parsed.ptr!=text.data()+text.size()||exact<0||std::to_string(exact)!=text)throw Error("LOCATOR_TYPE","Locator revision requires canonical nonnegative signed64 decimal");
    return static_cast<std::uint64_t>(exact);
}
void cleanup(ClientData data,Tcl_Interp*){delete static_cast<Context*>(data);}
void args(int n,int lo,int hi,const char* help){if(n<lo||n>hi)throw Error("ARGUMENTS",std::string("Usage: workspaceNative ")+help);}
int command(ClientData data,Tcl_Interp* i,int n,Tcl_Obj* const a[]){
    try{
        auto& c=*static_cast<Context*>(data);args(n,2,20,"operation ...");auto op=string(a[1]);
        if(op=="capsule_inspect"){args(n,3,3,"capsule_inspect path");Tcl_SetObjResult(i,encode(i,Store::capsule_inspect(string(a[2]))));return TCL_OK;}
        if(op=="typed_equal"){args(n,4,4,"typed_equal first second");Tcl_SetObjResult(i,Tcl_NewBooleanObj(decode(i,a[2])==decode(i,a[3])));return TCL_OK;}
        if(op=="typed_equivalent"){args(n,4,4,"typed_equivalent first second");Tcl_SetObjResult(i,Tcl_NewBooleanObj(typed_equivalent(decode(i,a[2]),decode(i,a[3]))));return TCL_OK;}
        if(op=="value_encode"){
            args(n,3,3,"value_encode typed_value");auto bytes=typed_value_encode(decode(i,a[2]));
            Tcl_SetObjResult(i,Tcl_NewByteArrayObj(reinterpret_cast<const unsigned char*>(bytes.data()),static_cast<int>(bytes.size())));return TCL_OK;
        }
        if(op=="value_decode"){
            args(n,3,3,"value_decode native_typed_bytes");int length=0;auto* bytes=Tcl_GetByteArrayFromObj(a[2],&length);
            if(length<0||length>64*1024*1024)throw Error("LIMIT","Typed Value transport exceeds 64 MiB");
            Tcl_SetObjResult(i,encode(i,typed_value_decode(std::string(reinterpret_cast<const char*>(bytes),static_cast<std::size_t>(length)))));return TCL_OK;
        }
        if(op=="json_decode"){args(n,3,3,"json_decode explicit_json_transport");Tcl_SetObjResult(i,encode(i,workspace_json_decode(string(a[2]))));return TCL_OK;}
        if(op=="json_encode_lexical"){args(n,3,3,"json_encode_lexical typed_value");Tcl_SetObjResult(i,text(workspace_json_encode(decode(i,a[2]),true)));return TCL_OK;}
        if(op=="json_encode"){args(n,3,3,"json_encode typed_value");Tcl_SetObjResult(i,text(workspace_json_encode(decode(i,a[2]))));return TCL_OK;}
        if(op=="mathematical_json_canonical"||op=="mathematical_json_sha256"){
            args(n,3,3,"mathematical_json_canonical|mathematical_json_sha256 utf8_json_bytearray");
            auto json=mathematical_bytes(a[2],gx::mathematics::v1::carrier_payload_limit);
            Tcl_SetObjResult(i,text(op=="mathematical_json_canonical"?gx::mathematics::v1::mathematical_json_canonical(json):gx::mathematics::v1::mathematical_json_sha256(json)));return TCL_OK;
        }
        if(op=="mathematical_carrier_encode"){
            args(n,3,3,"mathematical_carrier_encode utf8_json_bytearray");auto bytes=gx::mathematics::v1::mathematical_carrier_encode(mathematical_bytes(a[2],gx::mathematics::v1::carrier_payload_limit));
            Tcl_SetObjResult(i,Tcl_NewByteArrayObj(reinterpret_cast<const unsigned char*>(bytes.data()),static_cast<int>(bytes.size())));return TCL_OK;
        }
        if(op=="mathematical_carrier_sha256"){
            args(n,3,3,"mathematical_carrier_sha256 bounded_carrier_bytearray");
            auto bytes=mathematical_bytes(a[2],gx::mathematics::v1::carrier_header_bytes+gx::mathematics::v1::carrier_payload_limit);
            auto digest=gx::mathematics::v1::carrier_digest(bytes);
            static constexpr char hex[]="0123456789abcdef";
            std::string result;result.reserve(64);
            for(auto byte:digest){result+=hex[byte>>4];result+=hex[byte&15];}
            Tcl_SetObjResult(i,text(result));return TCL_OK;
        }
        if(op=="mathematical_carrier_decode"){
            args(n,3,3,"mathematical_carrier_decode bounded_carrier_bytearray");
            auto bytes=mathematical_bytes(a[2],gx::mathematics::v1::carrier_header_bytes+gx::mathematics::v1::carrier_payload_limit);
            Tcl_SetObjResult(i,text(gx::mathematics::v1::mathematical_carrier_decode(bytes)));return TCL_OK;
        }
        if(op=="open"||op=="open_readonly"){args(n,3,3,"open|open_readonly database_path");if(c.stores.size()>=8)throw Error("LIMIT","Too many active Workspace Session stores");auto s=std::make_unique<Store>(string(a[2]),op=="open_readonly"?OpenMode::read_only:OpenMode::read_write);auto h="workspace-store#"+std::to_string(++c.serial);c.stores.emplace(h,std::move(s));Tcl_SetObjResult(i,text(h));return TCL_OK;}
        args(n,3,20,"operation store ...");auto found=c.stores.find(string(a[2]));if(found==c.stores.end())throw Error("CLOSED","Unknown or closed Workspace Session handle");auto& store=*found->second;
        if(op=="close"){args(n,3,3,"close store");store.close();c.stores.erase(found);Tcl_SetObjResult(i,text("closed"));}
        else if(op=="flush_all"){args(n,3,3,"flush_all store");store.flush_all();Tcl_SetObjResult(i,text("durable"));}
        else if(op=="register"){
            args(n,8,8,"register store provider owner schema version required_fields");Schema s{string(a[3]),string(a[4]),string(a[5]),string(a[6]),{}};
            Tcl_DictSearch search;Tcl_Obj *key,*value;int done;check(Tcl_DictObjFirst(i,a[7],&search,&key,&value,&done),i);try{for(;!done;Tcl_DictObjNext(&search,&key,&value,&done))s.required.emplace(string(key),kind(string(value)));}catch(...){Tcl_DictObjDone(&search);throw;}Tcl_DictObjDone(&search);store.register_schema(std::move(s));Tcl_SetObjResult(i,text("registered"));
        }
        else if(op=="create"){args(n,8,8,"create store provider name typed_state typed_properties typed_provenance");Tcl_SetObjResult(i,receipt(i,store.create(string(a[3]),string(a[4]),decode(i,a[5]),decode(i,a[6]),decode(i,a[7]))));}
        else if(op=="resource_create_prepare"){
            args(n,5,5,"resource_create_prepare store provider name");
            Tcl_SetObjResult(i,identity(i,store.resource_create_prepare(string(a[3]),string(a[4]))));
        }
        else if(op=="resource_create_check"||op=="resource_create_abort"){
            args(n,5,5,"resource_create_check|resource_create_abort store id generation");
            Identity stage{string(a[3]),string(a[4]),1};
            if(op=="resource_create_check")store.resource_create_check(stage);
            else store.resource_create_abort(stage);
        }
        else if(op=="resource_create_commit"){
            args(n,8,8,"resource_create_commit store id generation state properties provenance");
            Identity stage{string(a[3]),string(a[4]),1};
            Tcl_SetObjResult(i,receipt(i,store.resource_create_commit(stage,decode(i,a[5]),decode(i,a[6]),decode(i,a[7]))));
        }
        else if(op=="duplicate"){args(n,7,7,"duplicate store id generation revision name");Tcl_SetObjResult(i,receipt(i,store.duplicate({string(a[3]),string(a[4]),integer(i,a[5])},string(a[6]))));}
        else if(op=="transition_prepare"){args(n,7,7,"transition_prepare store id generation revision typed_intent");Tcl_SetObjResult(i,text(store.transition_prepare({string(a[3]),string(a[4]),integer(i,a[5])},decode_transition_intent(i,a[6]))));}
        else if(op=="transition_list"){args(n,3,3,"transition_list store");Tcl_SetObjResult(i,encode(i,store.transition_list()));}
        else if(op=="transition_commit"){args(n,9,9,"transition_commit store token id generation revision typed_state typed_properties");Tcl_SetObjResult(i,receipt(i,store.transition_commit(string(a[3]),{string(a[4]),string(a[5]),integer(i,a[6])},decode(i,a[7]),decode(i,a[8]))));}
        else if(op=="transition_finish"){args(n,4,4,"transition_finish store token");store.transition_finish(string(a[3]));Tcl_SetObjResult(i,text("durable"));}
        else if(op=="capsule_export"){args(n,7,7,"capsule_export store id generation revision newpath");store.capsule_export({string(a[3]),string(a[4]),integer(i,a[5])},string(a[6]));Tcl_SetObjResult(i,text("durable"));}
        else if(op=="capsule_import"){args(n,5,5,"capsule_import store path name");Tcl_SetObjResult(i,receipt(i,store.capsule_import(string(a[3]),string(a[4]))));}
        else if(op=="lineage"){args(n,4,4,"lineage store id");Tcl_SetObjResult(i,encode(i,store.lineage(string(a[3]))));}
        else if(op=="admission_owners_get"||op=="admission_owners_cas"){
            args(n,op=="admission_owners_get"?4:6,op=="admission_owners_get"?4:6,"admission_owners_get|admission_owners_cas store typed_scope ?expected_revision typed_record?");
            auto value=op=="admission_owners_get"?store.admission_owners_get(locator_decode(i,a[3])):store.admission_owners_cas(locator_decode(i,a[3]),locator_revision(a[4]),locator_decode(i,a[5]));
            auto* result=Tcl_NewDictObj();number(i,result,"revision",static_cast<std::uint64_t>(value.fields.at("revision").integer));put(i,result,"value",encode(i,value.fields.at("value")));Tcl_SetObjResult(i,result);
        }
        else if(op=="checkpoint"){args(n,3,3,"checkpoint store");store.checkpoint();Tcl_SetObjResult(i,text("durable"));}
        else if(op=="resource_references"){args(n,4,4,"resource_references store id");store.metadata(string(a[3]));Tcl_SetObjResult(i,encode(i,store.retained_references({},string(a[3]))));}
        else if(op=="get"){args(n,4,4,"get store id");auto w=store.get(string(a[3]));Tcl_Obj* d=metadata(i,store.metadata(w.identity.id));put(i,d,"state",encode(i,w.state));put(i,d,"properties",encode(i,w.properties));put(i,d,"provenance",encode(i,w.provenance));put(i,d,"notes",w.notes);Tcl_SetObjResult(i,d);}
        else if(op=="metadata"){args(n,4,4,"metadata store id");Tcl_SetObjResult(i,metadata(i,store.metadata(string(a[3]))));}
        else if(op=="properties"){args(n,4,4,"properties store id");Tcl_SetObjResult(i,encode(i,store.properties(string(a[3]))));}
        else if(op=="save_properties"){args(n,7,7,"save_properties store id generation revision typed_properties");Tcl_SetObjResult(i,receipt(i,store.save_properties({string(a[3]),string(a[4]),integer(i,a[5])},decode(i,a[6]))));}
        else if(op=="notes_get"){args(n,4,4,"notes_get store id");Tcl_SetObjResult(i,text(store.note_text(string(a[3]))));}
        else if(op=="resource_owner_generation"){args(n,4,4,"resource_owner_generation store id");Tcl_SetObjResult(i,text(store.resource_owner_generation(string(a[3]))));}
        else if(op=="retired_history_owner"){
            args(n,4,4,"retired_history_owner store id");
            const auto owner=store.retired_history_owner(string(a[3]));
            if(owner){
                Tcl_Obj* result=identity(i,owner->identity);
                put(i,result,"module_id",owner->owner);
                put(i,result,"provider_id",owner->provider);
                Tcl_SetObjResult(i,result);
            }
        }
        else if(op=="retired_owner_generation"){args(n,4,4,"retired_owner_generation store id");Tcl_SetObjResult(i,text(store.retired_owner_generation(string(a[3]))));}
        else if(op=="retained_references"){args(n,3,5,"retained_references store ?exclude_workspace? ?only_workspace?");Tcl_SetObjResult(i,encode(i,store.retained_references(n>=4?string(a[3]):std::string{},n==5?string(a[4]):std::string{})));}
        else if(op=="register_resource_owner"){args(n,5,5,"register_resource_owner store id generation");store.register_resource_owner(string(a[3]),string(a[4]));Tcl_SetObjResult(i,text("registered"));}
        else if(op=="history_save"){
            args(n,10,10,"history_save store id generation revision name typed_record typed_auxiliary typed_context");
            auto result=store.history_save({string(a[3]),string(a[4]),integer(i,a[5])},string(a[6]),decode(i,a[7]),decode(i,a[8]),decode(i,a[9]));auto d=receipt(i,result.first);put(i,d,"archive_id",result.second);Tcl_SetObjResult(i,d);
        }
        else if(op=="history_list"){args(n,4,4,"history_list store id");Tcl_SetObjResult(i,encode(i,store.history_list(string(a[3]))));}
        else if(op=="history_get"){args(n,5,5,"history_get store id archive_id");Tcl_SetObjResult(i,encode(i,store.history_get(string(a[3]),string(a[4]))));}
        else if(op=="history_rename"||op=="history_delete"){
            args(n,8,8,"history_rename|history_delete store id generation revision archive_id name|confirmed");Identity expected{string(a[3]),string(a[4]),integer(i,a[5])};Receipt r;
            if(op=="history_rename")r=store.history_rename(expected,string(a[6]),string(a[7]));
            else{int confirmed;check(Tcl_GetBooleanFromObj(i,a[7],&confirmed),i);r=store.history_delete(expected,string(a[6]),confirmed!=0);}Tcl_SetObjResult(i,receipt(i,r));
        }
        else if(op=="query"){
            args(n,3,8,"query store ?provider owner name_prefix offset limit?");Query q;if(n>=4)q.provider=string(a[3]);if(n>=5)q.owner=string(a[4]);if(n>=6)q.name_prefix=string(a[5]);if(n>=7)q.offset=integer(i,a[6]);if(n>=8)q.limit=integer(i,a[7]);Tcl_Obj* rows=Tcl_NewListObj(0,nullptr);for(const auto& r:store.query(q))check(Tcl_ListObjAppendElement(i,rows,metadata(i,r)),i);Tcl_SetObjResult(i,rows);
        }
        else if(op=="status"||op=="flush"){args(n,4,4,"status|flush store id");if(op=="status"){auto result=store.status_with_retry(string(a[3]));Tcl_SetObjResult(i,receipt(i,result.first,result.second));}else Tcl_SetObjResult(i,receipt(i,store.flush(string(a[3]))));}
        else if(op=="retry"){args(n,6,6,"retry store id generation revision");Tcl_SetObjResult(i,receipt(i,store.retry({string(a[3]),string(a[4]),integer(i,a[5])})));}
        else if(op=="save"||op=="rename"||op=="notes"||op=="delete"){
            args(n,op=="save"?8:7,op=="save"?8:7,"save|rename|notes|delete store id generation revision value ?properties?");Identity expected{string(a[3]),string(a[4]),integer(i,a[5])};Receipt r;
            if(op=="save")r=store.save(expected,decode(i,a[6]),decode(i,a[7]));else if(op=="rename")r=store.rename(expected,string(a[6]));else if(op=="notes")r=store.notes(expected,string(a[6]));else{int confirmed;check(Tcl_GetBooleanFromObj(i,a[6],&confirmed),i);r=store.erase(expected,confirmed!=0);}Tcl_SetObjResult(i,receipt(i,r));
        }
        else throw Error("OPERATION","Unsupported native Workspace operation");
        return TCL_OK;
    }catch(const Error& e){Tcl_SetObjResult(i,Tcl_NewStringObj(e.what(),-1));Tcl_SetErrorCode(i,"GX","WORKSPACE",e.code.c_str(),nullptr);return TCL_ERROR;}
    catch(const std::exception& e){Tcl_SetObjResult(i,Tcl_NewStringObj(e.what(),-1));Tcl_SetErrorCode(i,"GX","WORKSPACE","INTERNAL",nullptr);return TCL_ERROR;}
}
}
extern "C" int Gxtxt_workspace_Init(Tcl_Interp* i){
    if(!Tcl_InitStubs(i,"8.6",0))return TCL_ERROR;
    if(!Tcl_FindNamespace(i,"::GX",nullptr,0))Tcl_CreateNamespace(i,"::GX",nullptr,nullptr);
    auto* c=new Context;Tcl_SetAssocData(i,"GX.Workspace.v1",cleanup,c);Tcl_CreateObjCommand(i,"::GX::workspaceNative",command,c,nullptr);return Tcl_PkgProvide(i,"gxtxt_workspace","1.0");
}
