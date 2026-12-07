// SPDX-License-Identifier: GPL-3.0-or-later
#include "network_data.hpp"
namespace network_gui {
using V=gx::WorkspaceValue;
using namespace network_data;
// Component IDs follow the preserved fixed-workflow components 1..25.
constexpr unsigned network_tab=26,help=27,network_id=28,volume=29,start=30,end=31,samples=32,method=33,reltol=34,abstol=35,maxstep=36,settings=37;
constexpr unsigned species_tab=38,sid=39,formula=40,elements=41,charge=42,initial=43,unit=44,reservoir=45,atol=46,sget=47,sput=48,sdelete=49;
constexpr unsigned parameter_tab=50,pid=51,pvalue=52,punit=53,pget=54,pput=55,pdelete=56;
constexpr unsigned reaction_tab=57,rid=58,kind=59,stoich=60,rate_type=61,basis=62,constant=63,orders=64,expression=65,rget=66,rput=67,rdelete=68;
constexpr unsigned exchange_tab=69,source=70,load=71,json_text=72,import_text=73,export_text=74,validate=75,save_model=76,solve=77,summary=78,initial_basis=79,element_symbol=80,element_count=81,element_set=82,participant_species=83,coefficient=84,kinetic_order=85,participant_set=86,participant_remove=87,snew=88,rnew=89,pnew=90;
constexpr unsigned forcing_tab=91,fid=92,fdataset=93,fx=94,fy=95,fnamespace=96,fstart=97,fcount=98,fnew=99,fget=100,fput=101,fdelete=102,freview=103,fhelp=104;
constexpr unsigned species_committed=105, parameter_committed=106, reaction_committed=107, forcing_committed=108, network_namespace=109;
V model;
inline std::string in(gx::Host& h,unsigned c){return h.input(c);}
inline V str(gx::Host& h,unsigned c){return gx::workspace_text(in(h,c));}
inline V num(gx::Host& h,unsigned c){return gx::workspace_number(number(in(h,c)));}
inline V blank(){return gx::workspace_object({{"schema",gx::workspace_text("gxtxt.reaction_network.v1")},{"id",gx::workspace_text("UserNetwork")},{"volume_m3",gx::workspace_number(1)},{"species",gx::workspace_array()},{"parameters",gx::workspace_array()},{"reactions",gx::workspace_array()},{"time",gx::workspace_object({{"start_s",gx::workspace_number(0)},{"end_s",gx::workspace_number(10)},{"samples",gx::workspace_integer(101)}})},{"solver",gx::workspace_object({{"method",gx::workspace_text("ode45")},{"reltol",gx::workspace_number(1e-6)},{"abstol",gx::workspace_number(1e-9)},{"max_step",gx::workspace_number(1)}})}});}
inline V& state(){if(model.kind!=V::Kind::object)model=blank();return model;}
inline V array(const V& m,const char* key){V a=get(m,key);if(a.kind!=V::Kind::array)throw std::runtime_error("Network species, parameters and reactions must be JSON arrays.");return a;}
inline V forcing_rows(){auto it=state().fields.find("forcings");return it==state().fields.end()?gx::workspace_array():array(state(),"forcings");}
inline void shape(const V& m){if(m.kind!=V::Kind::object||text(m,"schema")!="gxtxt.reaction_network.v1")throw std::runtime_error("Select a gxtxt.reaction_network.v1 JSON network.");for(auto key:{"species","parameters","reactions"})array(m,key);if(m.fields.count("forcings"))array(m,"forcings");}
inline void render_text(gx::Host& h,unsigned target,const std::string& value){
 // Typed text runs are the public operation for declared read-only log/text.
 const auto runs=gx::workspace_object({{"replace",gx::workspace_flag(true)},{"runs",gx::workspace_array({gx::workspace_object({{"text",gx::workspace_text(value)}})})}});
 h.text_runs(target,json(runs).c_str());
}
inline void render_ids(gx::Host& h, unsigned target, const char* heading, const V& rows) {
 std::string list=heading;
 if(rows.elements.empty())list+="None";
 for(const auto& row:rows.elements) {
  const auto id=text(row,"id");
  if(list.size()+id.size()>3500){list+=" …";break;}
  if(list.back()!=' ')list+=", ";
  list+=id;
 }
 render_text(h,target,list);
}
inline void render(gx::Host& h){
 // Host::text is a bounded label, not the full JSON transport. Preserve the
 // complete model in state/Workspace and the existing Export JSON action.
 const auto& m=state();
 const std::string label="Network: "+std::to_string(array(m,"species").elements.size())+" species, "+std::to_string(array(m,"parameters").elements.size())+" parameters, "+std::to_string(array(m,"reactions").elements.size())+" channels, "+std::to_string(forcing_rows().elements.size())+" time forcings. Full model: Export JSON to text.";
 render_text(h,summary,label);
 render_ids(h,species_committed,"Committed species: ",array(m,"species"));
 render_ids(h,parameter_committed,"Committed parameters: ",array(m,"parameters"));
 render_ids(h,reaction_committed,"Committed channels: ",array(m,"reactions"));
 render_ids(h,forcing_committed,"Committed time inputs: ",forcing_rows());
}
inline void set(gx::Host& h,unsigned c,const V& v){
 if(c==volume||c==start||c==end||c==samples||c==reltol||c==abstol||c==maxstep||c==atol){
   if(v.kind!=V::Kind::integer&&v.kind!=V::Kind::real)throw std::runtime_error("Numeric network settings require numeric JSON values.");
   h.number(c,v.kind==V::Kind::integer?double(v.integer):v.real);
 }else h.input_text(c,v.kind==V::Kind::text?v.text:json(v));
}
inline void refresh(gx::Host& h){auto m=state();set(h,network_id,get(m,"id"));set(h,volume,get(m,"volume_m3"));auto t=get(m,"time"),s=get(m,"solver");set(h,start,get(t,"start_s"));set(h,end,get(t,"end_s"));set(h,samples,get(t,"samples"));set(h,method,get(s,"method"));set(h,reltol,get(s,"reltol"));set(h,abstol,get(s,"abstol"));set(h,maxstep,get(s,"max_step"));render(h);}
inline void settings_apply(gx::Host& h) {
 // Parse the full draft before changing committed settings or capturing it.
 auto next=state();
 next.fields["id"]=str(h,network_id);
 next.fields["volume_m3"]=num(h,volume);
 next.fields["time"]=gx::workspace_object({{"start_s",num(h,start)},{"end_s",num(h,end)},{"samples",num(h,samples)}});
 next.fields["solver"]=gx::workspace_object({{"method",str(h,method)},{"reltol",num(h,reltol)},{"abstol",num(h,abstol)},{"max_step",num(h,maxstep)}});
 model=next;
}
inline bool valid_prefix(const std::string& prefix) {
 const std::string letters="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz";
 const std::string safe=letters+"0123456789_.-";
 return !prefix.empty()&&prefix.size()<=101&&letters.find(prefix.front())!=std::string::npos&&prefix.find_first_not_of(safe)==std::string::npos;
}
inline void put(const char* key,V row){if(text(row,"id").empty())throw std::runtime_error("Enter a stable ID before committing this row.");auto a=std::string(key)=="forcings"?forcing_rows():array(state(),key);bool found=false;for(auto& x:a.elements)if(text(x,"id")==text(row,"id")){x=row;found=true;break;}if(!found)a.elements.push_back(row);state().fields[key]=a;}
inline V find(const char* key,const std::string& id){for(auto x:(std::string(key)=="forcings"?forcing_rows():array(state(),key)).elements)if(text(x,"id")==id)return x;throw std::runtime_error("No network row has that stable ID.");}
inline void erase(const char* key,const std::string& id){auto a=std::string(key)=="forcings"?forcing_rows():array(state(),key);std::vector<V> kept;bool found=false;for(auto x:a.elements)if(text(x,"id")==id)found=true;else kept.push_back(x);if(!found)throw std::runtime_error("No network row has that stable ID.");state().fields[key]=gx::workspace_array(kept);}
inline V map(gx::Host& h,unsigned c){V m=parse(in(h,c));if(m.kind!=V::Kind::object)throw std::runtime_error("Enter a JSON object mapping stable IDs to numbers.");return m;}
inline V dataset_binding(const std::string& id,const std::string& ns) {
 auto binding=gx::workspace_object({{"dataset_id",gx::workspace_text(id)}});
 if(!ns.empty())binding.fields["namespace"]=gx::workspace_text(ns);
 return binding;
}
inline void submit(gx::Host& h,const std::string& mode) {
 V inputs=gx::workspace_object();
 const auto prefix=in(h,9);
 if((mode=="solve"||mode=="save_model")&&!valid_prefix(prefix))
  throw std::runtime_error("Set a fresh output prefix above the tabs. Start with a letter and use only letters, digits, dot, underscore or hyphen.");
 if(mode=="import") {
  if(in(h,source).empty())throw std::runtime_error("Select a network JSON Dataset to import.");
  inputs.fields["network"]=dataset_binding(in(h,source),in(h,network_namespace));
 } else {
  settings_apply(h);
  for(const auto& f:forcing_rows().elements) {
   inputs.fields["forcing_"+text(f,"id")]=dataset_binding(text(f,"dataset_id"),text(f,"namespace"));
  }
 }
 h.script_bridge("run",gx::workspace_object({
  {"entrypoint",gx::workspace_text("network")},
  {"parameters",gx::workspace_object({{"mode",gx::workspace_text(mode)},{"network_json",gx::workspace_text(mode=="import"?"":json(state()))},{"output_prefix",gx::workspace_text(prefix)}})},
  {"inputs",inputs}
 }));
 h.text(1,"Job request sent. Check the Jobs tab for its status and result.");
}
inline const V* imported(const V& receipt){
 // A completed result receipt also echoes the original request. Its draft JSON
 // is not the imported Job output: follow only the public result envelope.
 if(receipt.kind!=V::Kind::object||text(receipt,"schema")!="gxtxt.viewer_bridge_receipt.v1"||text(receipt,"operation")!="result"||text(receipt,"status")!="completed")return nullptr;
 const auto job=text(receipt,"job_id");const auto outputField=receipt.fields.find("result");
 if(outputField==receipt.fields.end())return nullptr;
 const auto& output=outputField->second;
 if(job.empty()||output.kind!=V::Kind::object||text(output,"schema")!="gxtxt.viewer_bridge_result.v1"||text(output,"module_id")!="viewer.electrochemical_reaction_workflow"||text(output,"run_id")!=job||text(output,"action")!="run")return nullptr;
 const auto result=output.fields.find("result");
 if(result==output.fields.end()||result->second.kind!=V::Kind::object||text(result->second,"schema")!="gxtxt.reaction_network_execution.v1"||text(result->second,"run_id")!=job||(text(result->second,"mode")!="import"&&text(result->second,"mode")!="review_forcings"))return nullptr;
 const auto model=result->second.fields.find("network_json");
 return model!=result->second.fields.end()&&model->second.kind==V::Kind::text?&model->second:nullptr;
}
inline bool dispatch(gx::Host& h,const gx::Event& e){
 if(auto r=h.script_bridge_result()){auto p=imported(*r);if(p&&p->kind==V::Kind::text){V m=parse(p->text);shape(m);model=m;refresh(h);}}
 if(e.kind==gx::EventKind::open){refresh(h);return false;}
 if(e.kind!=gx::EventKind::invoke||e.component<26)return false;
 switch(e.component){
 case settings:settings_apply(h);break;
 case fnew:h.input_text(fid,"");h.input_text(fdataset,"");h.input_text(fx,"x");h.input_text(fy,"y");h.input_text(fnamespace,"");h.input_text(fstart,"0");h.input_text(fcount,"2");break;
 case fput:{auto id=in(h,fid);if(id.empty()||id.size()>48)throw std::runtime_error("Enter a bounded forcing symbol ID.");put("forcings",gx::workspace_object({{"id",str(h,fid)},{"dataset_id",str(h,fdataset)},{"time_variable_id",str(h,fx)},{"value_variable_id",str(h,fy)},{"namespace",str(h,fnamespace)},{"row_start",num(h,fstart)},{"row_count",num(h,fcount)},{"method",gx::workspace_text("linear")},{"extrapolation",gx::workspace_text("error")},{"clock",gx::workspace_text("elapsed")}}));break;}
 case fget:{auto f=find("forcings",in(h,fid));for(auto p:std::vector<std::pair<unsigned,std::string>>{{fdataset,"dataset_id"},{fx,"time_variable_id"},{fy,"value_variable_id"},{fnamespace,"namespace"},{fstart,"row_start"},{fcount,"row_count"}})set(h,p.first,get(f,p.second));break;}
 case fdelete:erase("forcings",in(h,fid));break;
 case freview:submit(h,"review_forcings");return true;
 case snew:h.input_text(sid,"");h.input_text(formula,"");h.input_text(elements,"{}");h.input_text(charge,"");h.input_text(initial,"0");h.input_text(unit,"mol");h.input_text(initial_basis,"amount");h.input_text(reservoir,"false");h.number(atol,1e-9);break;
 case rnew:h.input_text(rid,"");h.input_text(stoich,"{}");h.input_text(orders,"{}");h.input_text(kind,"homogeneous");h.input_text(rate_type,"mass_action");h.input_text(basis,"amount");h.input_text(constant,"");h.input_text(expression,"");break;
 case pnew:h.input_text(pid,"");h.input_text(pvalue,"1");h.input_text(punit,"1");break;
 case sput:{std::string c=in(h,charge);V q=c.empty()?V():num(h,charge);put("species",gx::workspace_object({{"id",str(h,sid)},{"formula",str(h,formula)},{"elements",map(h,elements)},{"charge",q},{"initial_value",num(h,initial)},{"initial_basis",str(h,initial_basis)},{"unit",str(h,unit)},{"signed_reservoir",gx::workspace_flag(in(h,reservoir)=="true")},{"absolute_tolerance_mol",num(h,atol)}}));break;}
 case sget:{V s=find("species",in(h,sid));set(h,formula,get(s,"formula"));set(h,elements,get(s,"elements"));auto q=get(s,"charge");h.input_text(charge,q.kind==V::Kind::null?"":json(q));set(h,initial,get(s,"initial_value"));set(h,initial_basis,get(s,"initial_basis"));set(h,unit,get(s,"unit"));set(h,reservoir,get(s,"signed_reservoir"));set(h,atol,get(s,"absolute_tolerance_mol"));break;}
 case element_set:{V m=map(h,elements);std::string id=in(h,element_symbol);double count=number(in(h,element_count));if(count==0)m.fields.erase(id);else m.fields[id]=gx::workspace_number(count);h.input_text(elements,json(m));break;}
 case participant_set:{V st=map(h,stoich),o=map(h,orders);std::string id=in(h,participant_species);double nu=number(in(h,coefficient)),order=number(in(h,kinetic_order));if(nu==0)st.fields.erase(id);else st.fields[id]=gx::workspace_number(nu);if(order==0)o.fields.erase(id);else o.fields[id]=gx::workspace_number(order);h.input_text(stoich,json(st));h.input_text(orders,json(o));break;}
 case participant_remove:{V st=map(h,stoich),o=map(h,orders);st.fields.erase(in(h,participant_species));o.fields.erase(in(h,participant_species));h.input_text(stoich,json(st));h.input_text(orders,json(o));break;}
 case sdelete:erase("species",in(h,sid));break;
 case pput:put("parameters",gx::workspace_object({{"id",str(h,pid)},{"value",num(h,pvalue)},{"unit",str(h,punit)}}));break;
 case pget:{V p=find("parameters",in(h,pid));set(h,pvalue,get(p,"value"));set(h,punit,get(p,"unit"));break;}
 case pdelete:erase("parameters",in(h,pid));break;
 case rput:put("reactions",gx::workspace_object({{"id",str(h,rid)},{"kind",str(h,kind)},{"stoichiometry",map(h,stoich)},{"rate_type",str(h,rate_type)},{"rate_basis",str(h,basis)},{"rate_constant",str(h,constant)},{"orders",map(h,orders)},{"expression",str(h,expression)}}));break;
 case rget:{V r=find("reactions",in(h,rid));for(auto p:std::vector<std::pair<unsigned,std::string>>{{kind,"kind"},{stoich,"stoichiometry"},{rate_type,"rate_type"},{basis,"rate_basis"},{constant,"rate_constant"},{orders,"orders"},{expression,"expression"}})set(h,p.first,get(r,p.second));break;}
 case rdelete:erase("reactions",in(h,rid));break;
 case import_text:{V m=parse(in(h,json_text));shape(m);model=m;refresh(h);break;}
 case export_text:settings_apply(h);h.input_text(json_text,json(state()));break;
 case load:submit(h,"import");return true;
 case validate:submit(h,"validate");return true;
 case save_model:submit(h,"save_model");return true;
 case solve:submit(h,"solve");return true;
 default:return false;
 }render(h);h.text(1,"Editor updated. Commit species, parameter and reaction rows before running.");return true;
}
}
