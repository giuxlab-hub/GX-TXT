// SPDX-License-Identifier: GPL-3.0-or-later
// Bounded data-only JSON transport; no expression/code execution.
#include <limits>
#include <cstdlib>
#include <cstdio>

#include <stdexcept>
namespace network_data {
using V=gx::WorkspaceValue;
inline bool finite(double d){return d==d&&d<=std::numeric_limits<double>::max()&&d>=-std::numeric_limits<double>::max();}
inline std::string quote(const std::string& s){std::string o="\"";const char* hex="0123456789abcdef";for(unsigned char c:s){if(c=='"'||c=='\\'){o+='\\';o+=char(c);}else if(c<32){o+="\\u00";o+=hex[c>>4];o+=hex[c&15];}else o+=char(c);}return o+'"';}
inline std::string json(const V& v){switch(v.kind){case V::Kind::text:return quote(v.text);case V::Kind::integer:return std::to_string(v.integer);case V::Kind::real:{if(!finite(v.real))throw std::runtime_error("Network numbers must be finite.");char buffer[64];int n=std::snprintf(buffer,sizeof(buffer),"%.17g",v.real);if(n<1||n>=int(sizeof(buffer)))throw std::runtime_error("Number serialization failed.");return std::string(buffer);}case V::Kind::boolean:return v.integer?"true":"false";case V::Kind::null:return "null";case V::Kind::array:{std::string s="[";for(auto& x:v.elements){if(s.size()>1)s+=",";s+=json(x);}return s+"]";}case V::Kind::object:{std::string s="{";for(auto& x:v.fields){if(s.size()>1)s+=",";s+=quote(x.first)+":"+json(x.second);}return s+"}";}default:throw std::runtime_error("Network files cannot contain managed resource handles.");}}
struct Parser {
 const std::string& s;size_t p=0,nodes=0;
 void ws(){while(p<s.size()&&(s[p]==' '||s[p]=='\n'||s[p]=='\r'||s[p]=='\t'))++p;}
 [[noreturn]] void fail(){throw std::runtime_error("Invalid or oversized network JSON data.");}
 char take(){if(p==s.size())fail();return s[p++];}
 unsigned hex(){unsigned n=0;for(int i=0;i<4;i++){char c=take();n*=16;if(c>='0'&&c<='9')n+=c-'0';else if(c>='a'&&c<='f')n+=c-'a'+10;else if(c>='A'&&c<='F')n+=c-'A'+10;else fail();}return n;}
 void utf8(std::string& out,unsigned c){if(c<128)out+=char(c);else if(c<2048){out+=char(192|(c>>6));out+=char(128|(c&63));}else if(c<65536){out+=char(224|(c>>12));out+=char(128|((c>>6)&63));out+=char(128|(c&63));}else{out+=char(240|(c>>18));out+=char(128|((c>>12)&63));out+=char(128|((c>>6)&63));out+=char(128|(c&63));}}
 std::string string(){if(take()!='"')fail();std::string out;while(true){unsigned char c=take();if(c=='"')return out;if(c<32)fail();if(c!='\\'){out+=char(c);continue;}char e=take();switch(e){case '"':case '\\':case '/':out+=e;break;case 'b':out+='\b';break;case 'f':out+='\f';break;case 'n':out+='\n';break;case 'r':out+='\r';break;case 't':out+='\t';break;case 'u':{unsigned u=hex();if(u>=0xd800&&u<=0xdbff){if(take()!='\\'||take()!='u')fail();unsigned l=hex();if(l<0xdc00||l>0xdfff)fail();u=65536+((u-0xd800)<<10)+(l-0xdc00);}else if(u>=0xdc00&&u<=0xdfff)fail();if(u==0)fail();utf8(out,u);break;}default:fail();}}}
 V value(unsigned depth=0){ws();if(depth>32||++nodes>20000||p>=s.size())fail();char c=s[p];if(c=='"')return gx::workspace_text(string());if(c=='{'||c=='['){++p;V out=c=='{'?gx::workspace_object():gx::workspace_array();ws();char end=c=='{'?'}':']';if(p<s.size()&&s[p]==end){++p;return out;}while(true){ws();std::string key;if(c=='{'){key=string();ws();if(take()!=':')fail();}V item=value(depth+1);if(c=='{'){if(!out.fields.emplace(key,item).second)fail();}else out.elements.push_back(item);ws();char sep=take();if(sep==end)return out;if(sep!=',')fail();}}
 for(auto literal:{std::string("true"),std::string("false"),std::string("null")})if(s.compare(p,literal.size(),literal)==0){p+=literal.size();return literal=="null"?V():gx::workspace_flag(literal=="true");}
 size_t start=p;if(s[p]=='-')++p;if(p==s.size())fail();if(s[p]=='0')++p;else{if(s[p]<'1'||s[p]>'9')fail();while(p<s.size()&&s[p]>='0'&&s[p]<='9')++p;}if(p<s.size()&&s[p]=='.'){++p;size_t b=p;while(p<s.size()&&s[p]>='0'&&s[p]<='9')++p;if(p==b)fail();}if(p<s.size()&&(s[p]=='e'||s[p]=='E')){++p;if(p<s.size()&&(s[p]=='+'||s[p]=='-'))++p;size_t b=p;while(p<s.size()&&s[p]>='0'&&s[p]<='9')++p;if(p==b)fail();}double v=std::stod(s.substr(start,p-start));if(!finite(v))fail();return gx::workspace_number(v);
 }
 V parse(){if(s.size()>262144)fail();V out=value();ws();if(p!=s.size())fail();return out;}
};
inline V parse(const std::string& s){return Parser{s}.parse();}
inline V get(const V& v,const std::string& k){auto p=v.fields.find(k);return p==v.fields.end()?V():p->second;}
inline std::string text(const V& v,const std::string& k){return get(v,k).text;}
inline double number(const std::string& s){size_t pos=0;double d=std::stod(s,&pos);if(pos!=s.size()||!finite(d))throw std::runtime_error("Enter a finite number without trailing text.");return d;}
}
