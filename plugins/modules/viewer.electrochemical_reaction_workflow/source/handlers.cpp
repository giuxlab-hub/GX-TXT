// SPDX-License-Identifier: GPL-3.0-or-later
#include <string>
#include <vector>
#include <stdexcept>
#include "parameter_input.hpp"
#include "network_editor.hpp"
namespace reaction {
using Value=gx::WorkspaceValue;
constexpr unsigned status=1;
constexpr unsigned workspace=2;
constexpr unsigned pages=3;
constexpr unsigned model_page=4;
constexpr unsigned job_page=5;
constexpr unsigned intro=6;
constexpr unsigned model=7;
constexpr unsigned cases=8;
constexpr unsigned prefix=9;
constexpr unsigned paper=10;
constexpr unsigned baseline=11;
constexpr unsigned volume_m3=12;
constexpr unsigned current_A=13;
constexpr unsigned initial_N_g_m3=14;
constexpr unsigned background_NaCl_mol_m3=15;
constexpr unsigned F_C_mol=16;
constexpr unsigned M_N_g_mol=17;
constexpr unsigned run=18;
constexpr unsigned job_id=19;
constexpr unsigned status_job=20;
constexpr unsigned result=21;
constexpr unsigned reconnect=22;
constexpr unsigned log=23;
constexpr unsigned workspace_name=24;
constexpr unsigned save=25;
constexpr unsigned paper_namespace=110, baseline_namespace=111;
std::string last_job;
Value field(const Value& v,const std::string& k){auto i=v.fields.find(k);return i==v.fields.end()?Value():i->second;}
std::string text(const Value& v,const std::string& k){auto x=field(v,k);return x.kind==Value::Kind::text?x.text:std::string();}
void send(gx::Host& h,const char* action,const Value& request){h.script_bridge(action,request);h.text(status,"Managed request pending; authoritative Job state comes from Supervisor.");}
void inspect(gx::Host& h,const char* action){std::string id=h.input(job_id);if(id.empty())id=last_job;if(id.empty())throw std::runtime_error("Select an actual Supervisor Job ID.");send(h,action,gx::workspace_object({{"job_id",gx::workspace_text(id)}}));}
double number(gx::Host& h,unsigned id){return parse_parameter(h.input(id),id==volume_m3||id==initial_N_g_m3||id==F_C_mol||id==M_N_g_mol);}
void submit(gx::Host& h){
  const std::string selected=h.input(model),source=h.input(paper),base=h.input(baseline),out=h.input(prefix);
  if(!network_gui::valid_prefix(out))throw std::runtime_error("Set a fresh output prefix above the tabs.");
  if(source.empty())throw std::runtime_error("Select the reviewed source paper.");
  if(selected=="fast_reviewed"&&base.empty())throw std::runtime_error("Fast model requires verified fresh native reduced checkpoints.");
  auto params=gx::workspace_object({{"model_id",gx::workspace_text(selected)},{"case_set",gx::workspace_text(h.input(cases))},{"output_prefix",gx::workspace_text(out)},{"volume_m3",gx::workspace_number(number(h,volume_m3))},{"current_A",gx::workspace_number(number(h,current_A))},{"initial_N_g_m3",gx::workspace_number(number(h,initial_N_g_m3))},{"background_NaCl_mol_m3",gx::workspace_number(number(h,background_NaCl_mol_m3))},{"F_C_mol",gx::workspace_number(number(h,F_C_mol))},{"M_N_g_mol",gx::workspace_number(number(h,M_N_g_mol))}});
  auto inputs=gx::workspace_object({{"primary",network_gui::dataset_binding(source,h.input(paper_namespace))}});
  if(selected=="fast_reviewed")inputs.fields["baseline"]=network_gui::dataset_binding(base,h.input(baseline_namespace));
  // CORE resolves exact namespace/revision and freezes both sources on admission.
  send(h,"run",gx::workspace_object({{"entrypoint",gx::workspace_text("reaction")},{"parameters",params},{"inputs",inputs}}));
}
void show_job(gx::Host& h, const Value& receipt) {
  if(text(receipt,"schema")!="gxtxt.viewer_bridge_receipt.v1")return;
  const auto id=text(receipt,"job_id"), status_code=text(receipt,"status"), error=text(receipt,"error");
  if(!id.empty()){last_job=id;h.input_text(job_id,id);}
  h.text(status,error.empty()?"Job response received. See the Jobs tab.":"Job request refused. See the Jobs tab.");
  std::string message="Job: "+(id.empty()?"none selected":id)+"\nStatus: "+status_code;
  const auto state=text(receipt,"state");
  if(!state.empty())message+="\nSupervisor state: "+state;
  if(!error.empty())message+="\n"+error;
  const auto envelope=field(receipt,"result");
  if(!id.empty()&&status_code=="completed"&&text(receipt,"operation")=="result"&&
     text(envelope,"schema")=="gxtxt.viewer_bridge_result.v1"&&
     text(envelope,"module_id")=="viewer.electrochemical_reaction_workflow"&&text(envelope,"run_id")==id) {
   const auto result=field(envelope,"result");
   const auto composition=text(result,"composition_status");
   if(!composition.empty())message+="\nComposition: "+composition;
   const auto published=field(result,"publications");
   const auto model_id=text(field(result,"model_publication"),"dataset_id");
   if(!model_id.empty()||!published.elements.empty())message+="\n\nPublished Datasets:";
   if(!model_id.empty())message+="\n"+model_id;
   for(const auto& item:published.elements) {
    const auto dataset=text(item,"dataset_id");
    if(!dataset.empty()&&message.size()+dataset.size()<14000)message+="\n"+dataset;
   }
  }
  network_gui::render_text(h,log,message);
}
void dispatch(gx::Host& h,const gx::Event& e){
  if(network_gui::dispatch(h,e))return;
  const auto* r=h.script_bridge_result();
  if(r&&r->kind==Value::Kind::object)show_job(h,*r);
  if(e.kind==gx::EventKind::open){h.text(status,"Build a network, or open a saved Workspace.");return;}
  if(e.kind!=gx::EventKind::invoke)return;
  switch(e.component){case run:submit(h);break;case status_job:inspect(h,"status");break;case result:inspect(h,"result");break;case reconnect:inspect(h,"reconnect");break;case save:h.workspace().set_property("reaction_job",gx::workspace_text(last_job));h.workspace().save_as(h.input(workspace_name));break;default:break;}
}
}
void on_event(gx::Host& h,gx::State& s,const gx::Event& e){try{reaction::dispatch(h,e);++s.counter;}catch(const std::exception& err){h.text(reaction::status,"Operation refused. See the Jobs tab for details.");network_gui::render_text(h,reaction::log,err.what());}}
namespace gx {
WorkspaceValue on_workspace_capture(){return workspace_object({{"last_job",workspace_text(reaction::last_job)},{"network",network_gui::state()}});}
void on_workspace_validate(const WorkspaceValue& s){if(s.kind!=WorkspaceValue::Kind::object)throw std::runtime_error("Reaction Workspace requires an object.");}
void on_workspace_restore(const WorkspaceValue& s){reaction::last_job=reaction::text(s,"last_job");auto n=network_data::get(s,"network");if(n.kind!=WorkspaceValue::Kind::null){network_gui::shape(n);network_gui::model=n;}}
}
