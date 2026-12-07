// SPDX-License-Identifier: GPL-3.0-or-later
// Included inside the original surface owner's namespace. Only documented
// public C ABI records are declared; no private Pango/GObject data is read.
struct GxPangoAnalysis {
 void *shape_engine,*lang_engine,*font;
 std::uint8_t level,gravity,flags,script;
 void *language,*extra_attrs;
};
struct GxPangoItem {int offset,length,num_chars;GxPangoAnalysis analysis;};
struct GxPangoGlyphItem {GxPangoItem *item;void *glyphs;int y_offset,start_x_offset,end_x_offset;};
struct GxMathVariant {std::uint32_t glyph;std::int32_t advance;};
struct GxMathPart {std::uint32_t glyph;std::int32_t start_connector_length,end_connector_length,full_advance;std::uint32_t flags;};
struct MathFontFailure:std::runtime_error {
 const char *kind;
 MathFontFailure(const char *category,const char *message):std::runtime_error(message),kind(category){}
};
struct MathFontApi {
 bool available=false;std::string problem;void *hb=nullptr,*crypto=nullptr;
 void *(*iteratorNew)(PangoLayout*)=nullptr;void (*iteratorFree)(void*)=nullptr;
 const GxPangoGlyphItem *(*run)(void*)=nullptr;int (*nextRun)(void*)=nullptr;
 PangoFontDescription *(*describe)(void*)=nullptr;char *(*describeString)(const PangoFontDescription*)=nullptr;
 void (*freeString)(void*)=nullptr;void *(*fontHB)(void*)=nullptr;
 cairo_scaled_font_t *(*fontCairo)(void*)=nullptr;
 const char *(*version)()=nullptr;int (*versionAtLeast)(unsigned,unsigned,unsigned)=nullptr;
 void *(*face)(void*)=nullptr;unsigned (*faceIndex)(void*)=nullptr;unsigned (*glyphCount)(void*)=nullptr;unsigned (*upem)(void*)=nullptr;
 void *(*faceBlob)(void*)=nullptr;void *(*table)(void*,std::uint32_t)=nullptr;
 const char *(*blobData)(void*,unsigned*)=nullptr;void (*blobFree)(void*)=nullptr;
 void (*scale)(void*,int*,int*)=nullptr;void (*ppem)(void*,unsigned*,unsigned*)=nullptr;
 const int *(*variations)(void*,unsigned*)=nullptr;
 int (*hasMath)(void*)=nullptr;std::int32_t (*constant)(void*,int)=nullptr;
 int (*nominal)(void*,std::uint32_t,std::uint32_t*)=nullptr;
 unsigned (*variants)(void*,std::uint32_t,int,unsigned,unsigned*,GxMathVariant*)=nullptr;
 unsigned (*assembly)(void*,std::uint32_t,int,unsigned,unsigned*,GxMathPart*,std::int32_t*)=nullptr;
 std::int32_t (*overlap)(void*,int)=nullptr;
 int (*digest)(const void*,std::size_t,unsigned char*,unsigned*,const evp_md_st*,engine_st*)=nullptr;
 const evp_md_st *(*sha256)()=nullptr;
 template<class Function> bool bind(void *library,Function &fn,const char *name) {
  fn=reinterpret_cast<Function>(dlsym(library,name));
  if(!fn){problem=std::string("MATH font support requires public symbol ")+name;return false;}
  return true;
 }
 MathFontApi() {
  auto &p=pangoApi();
  if(!p.available){problem=p.problem;return;}
  if(p.versionCheck(1,44,0)){problem="MATH font support requires Pango 1.44 or later";return;}
  if(!pangoRunMetricsApi().available){problem=pangoRunMetricsApi().problem;return;}
  hb=dlopen("libharfbuzz.so.0",RTLD_NOW|RTLD_LOCAL);
  crypto=dlopen("libcrypto.so.3",RTLD_NOW|RTLD_LOCAL);
  if(!hb || !crypto){problem="MATH font support requires installed HarfBuzz and OpenSSL3 runtimes";return;}
  if(!bind(p.library,iteratorNew,"pango_layout_get_iter") || !bind(p.library,iteratorFree,"pango_layout_iter_free") ||
     !bind(p.library,run,"pango_layout_iter_get_run_readonly") || !bind(p.library,nextRun,"pango_layout_iter_next_run") ||
     !bind(p.library,describe,"pango_font_describe_with_absolute_size") || !bind(p.library,describeString,"pango_font_description_to_string") ||
     !bind(p.library,freeString,"g_free") || !bind(p.library,fontHB,"pango_font_get_hb_font") ||
     !bind(p.library,fontCairo,"pango_cairo_font_get_scaled_font") ||
     !bind(hb,version,"hb_version_string") || !bind(hb,versionAtLeast,"hb_version_atleast") ||
     !bind(hb,face,"hb_font_get_face") || !bind(hb,faceIndex,"hb_face_get_index") ||
     !bind(hb,glyphCount,"hb_face_get_glyph_count") || !bind(hb,upem,"hb_face_get_upem") ||
     !bind(hb,faceBlob,"hb_face_reference_blob") || !bind(hb,table,"hb_face_reference_table") ||
     !bind(hb,blobData,"hb_blob_get_data") || !bind(hb,blobFree,"hb_blob_destroy") ||
     !bind(hb,scale,"hb_font_get_scale") || !bind(hb,ppem,"hb_font_get_ppem") ||
     !bind(hb,variations,"hb_font_get_var_coords_normalized") || !bind(hb,hasMath,"hb_ot_math_has_data") ||
     !bind(hb,constant,"hb_ot_math_get_constant") || !bind(hb,nominal,"hb_font_get_nominal_glyph") ||
     !bind(hb,variants,"hb_ot_math_get_glyph_variants") || !bind(hb,assembly,"hb_ot_math_get_glyph_assembly") ||
     !bind(hb,overlap,"hb_ot_math_get_min_connector_overlap") ||
     !bind(crypto,digest,"EVP_Digest") || !bind(crypto,sha256,"EVP_sha256"))return;
  if(!versionAtLeast(1,3,3)){problem="MATH font support requires HarfBuzz 1.3.3 or later";return;}
  available=true;
  // Fixed OS libraries stay bound for the process lifetime, like PangoApi.
 }
 std::string hash(const char *bytes,unsigned length) {
  unsigned char output[32];unsigned size=0;
  if(digest(bytes,length,output,&size,sha256(),nullptr)!=1 || size!=32)
   throw MathFontFailure("Unavailable","Cannot hash the actual loaded font-face bytes");
  static const char hex[]="0123456789abcdef";std::string result;result.reserve(64);
  for(unsigned char byte:output){result+=hex[byte>>4];result+=hex[byte&15];}return result;
 }
};
MathFontApi &mathFontApi(){static MathFontApi api;return api;}
struct MathIterator {
 MathFontApi &api;void *value=nullptr;
 explicit MathIterator(MathFontApi &a):api(a){}
 ~MathIterator(){if(value)api.iteratorFree(value);}
};
struct MathBlob {
 MathFontApi &api;void *value;
 MathBlob(MathFontApi &a,void *v):api(a),value(v){if(!value)throw MathFontFailure("Unavailable","Font blob is unavailable");}
 ~MathBlob(){api.blobFree(value);}
};
std::string mathScalarUTF8(std::uint32_t scalar) {
 if(scalar<32 || scalar==127 || scalar==0x85 || scalar==0x2028 || scalar==0x2029 ||
    scalar>0x10ffff || (scalar>=0xd800 && scalar<=0xdfff))
  throw MathFontFailure("Input","MATH font input requires one non-control Unicode scalar");
 std::string result;
 if(scalar<0x80)result+=char(scalar);
 else if(scalar<0x800){result+=char(0xc0|(scalar>>6));result+=char(0x80|(scalar&63));}
 else if(scalar<0x10000){result+=char(0xe0|(scalar>>12));result+=char(0x80|((scalar>>6)&63));result+=char(0x80|(scalar&63));}
 else {result+=char(0xf0|(scalar>>18));result+=char(0x80|((scalar>>12)&63));result+=char(0x80|((scalar>>6)&63));result+=char(0x80|(scalar&63));}
 return result;
}
const char *mathConstantNames[]={
 "script_percent_scale_down","script_script_percent_scale_down","delimited_sub_formula_min_height","display_operator_min_height",
 "math_leading","axis_height","accent_base_height","flattened_accent_base_height","subscript_shift_down","subscript_top_max",
 "subscript_baseline_drop_min","superscript_shift_up","superscript_shift_up_cramped","superscript_bottom_min","superscript_baseline_drop_max",
 "sub_superscript_gap_min","superscript_bottom_max_with_subscript","space_after_script","upper_limit_gap_min","upper_limit_baseline_rise_min",
 "lower_limit_gap_min","lower_limit_baseline_drop_min","stack_top_shift_up","stack_top_display_style_shift_up","stack_bottom_shift_down",
 "stack_bottom_display_style_shift_down","stack_gap_min","stack_display_style_gap_min","stretch_stack_top_shift_up","stretch_stack_bottom_shift_down",
 "stretch_stack_gap_above_min","stretch_stack_gap_below_min","fraction_numerator_shift_up","fraction_numerator_display_style_shift_up",
 "fraction_denominator_shift_down","fraction_denominator_display_style_shift_down","fraction_numerator_gap_min","fraction_num_display_style_gap_min",
 "fraction_rule_thickness","fraction_denominator_gap_min","fraction_denom_display_style_gap_min","skewed_fraction_horizontal_gap","skewed_fraction_vertical_gap",
 "overbar_vertical_gap","overbar_rule_thickness","overbar_extra_ascender","underbar_vertical_gap","underbar_rule_thickness","underbar_extra_descender",
 "radical_vertical_gap","radical_display_style_vertical_gap","radical_rule_thickness","radical_extra_ascender","radical_kern_before_degree",
 "radical_kern_after_degree","radical_degree_bottom_raise_percent"};
struct MathFontCapture {
 MathFontApi &api;ShapedLayout layout;MathIterator iterator;void *font=nullptr,*hbFont=nullptr,*hbFace=nullptr;
 cairo_scaled_font_t *scaledFont=nullptr;std::string description,faceSHA,mathSHA;
 unsigned blobBytes=0,mathBytes=0,index=0,glyphs=0,unitsPerEm=0,ppemX=0,ppemY=0;
 int scaleX=0,scaleY=0;std::uint32_t nominalGlyph=0,scalar;bool math=false;
 std::vector<int> coordinates;
 MathFontCapture(cairo_t *cr,const std::string &family,double size,std::uint32_t codepoint,std::size_t *remaining=nullptr):
  api(mathFontApi()),layout(cr,family,size,mathScalarUTF8(codepoint)),iterator(api),scalar(codepoint) {
  if(!api.available)throw MathFontFailure("Unavailable",api.problem.c_str());
  iterator.value=api.iteratorNew(layout.layout);
  if(!iterator.value)throw MathFontFailure("Unavailable","Cannot inspect the actual shaped font run");
  unsigned runs=0;
  do {
   auto run=api.run(iterator.value);
   if(run && run->item && run->item->length>0) {
    if(++runs>1 || run->item->offset!=0 || run->item->length!=int(mathScalarUTF8(scalar).size()))
     throw MathFontFailure("Unavailable","Unicode scalar does not have one complete shaped font run");
    font=run->item->analysis.font;
   }
  }while(api.nextRun(iterator.value));
  if(!font)throw MathFontFailure("Unavailable","The actual shaped font is unavailable");
  auto descriptor=api.describe(font);char *string=nullptr;
  if(!descriptor)throw MathFontFailure("Unavailable","The actual font description is unavailable");
  try {
   string=api.describeString(descriptor);
   if(!string)throw MathFontFailure("Unavailable","The actual font description string is unavailable");
   description=string;
  }catch(...){if(string)api.freeString(string);pangoApi().fontFree(descriptor);throw;}
  api.freeString(string);pangoApi().fontFree(descriptor);
  if(description.size()>4096)throw MathFontFailure("Limit","Actual font description exceeds its bound");
  hbFont=api.fontHB(font);if(!hbFont)throw MathFontFailure("Unavailable","The actual font has no immutable HarfBuzz view");
  hbFace=api.face(hbFont);if(!hbFace)throw MathFontFailure("Unavailable","The actual font face is unavailable");
  api.scale(hbFont,&scaleX,&scaleY);api.ppem(hbFont,&ppemX,&ppemY);
  if(scaleX!=std::llround(size*1024) || scaleY!=std::llround(size*1024))
   throw MathFontFailure("Unavailable","Actual font scale is outside the fixed Pango-coordinate profile");
  unsigned count=0;auto values=api.variations(hbFont,&count);
  if(count>32 || (count && !values))throw MathFontFailure("Limit","Font variation coordinates exceed their bound");
  if(count)coordinates.assign(values,values+count);
  MathBlob blob(api,api.faceBlob(hbFace));auto bytes=api.blobData(blob.value,&blobBytes);
  if(!blobBytes || blobBytes>33554432 || !bytes)throw MathFontFailure("Limit","Actual font-face bytes are unavailable or exceed32MiB");
  if(remaining){if(blobBytes>*remaining)throw MathFontFailure("Limit","Frame font hashing exceeds64MiB");*remaining-=blobBytes;}
  faceSHA=api.hash(bytes,blobBytes);index=api.faceIndex(hbFace);glyphs=api.glyphCount(hbFace);unitsPerEm=api.upem(hbFace);
  if(!glyphs || glyphs>65535 || !unitsPerEm || unitsPerEm>65535)throw MathFontFailure("Limit","Font face exceeds the bounded OpenType profile");
  if(!api.nominal(hbFont,scalar,&nominalGlyph) || nominalGlyph>=glyphs)
   throw MathFontFailure("Unavailable","Unicode scalar has no nominal glyph in the actual shaped font");
  math=api.hasMath(hbFace)!=0;
  if(math) {
   MathBlob table(api,api.table(hbFace,0x4d415448));auto data=api.blobData(table.value,&mathBytes);
   if(!mathBytes || mathBytes>8388608 || !data)throw MathFontFailure("Limit","Actual MATH table exceeds its8MiB bound");
   if(remaining){if(mathBytes>*remaining)throw MathFontFailure("Limit","Frame font hashing exceeds64MiB");*remaining-=mathBytes;}
   mathSHA=api.hash(data,mathBytes);
  }
  scaledFont=api.fontCairo(font);
 }
 Tcl_Obj *context()const {
  Tcl_Obj *result=Tcl_NewDictObj();
  put(result,"schema",str("gxtxt.native2d.math_font_context.v1"));put(result,"face_sha256",str(faceSHA.c_str()));
  put(result,"face_index",Tcl_NewWideIntObj(index));put(result,"hb_scale_x",Tcl_NewIntObj(scaleX));put(result,"hb_scale_y",Tcl_NewIntObj(scaleY));
  put(result,"hb_ppem_x",Tcl_NewWideIntObj(ppemX));put(result,"hb_ppem_y",Tcl_NewWideIntObj(ppemY));
  Tcl_Obj *list=Tcl_NewListObj(0,nullptr);for(int value:coordinates)Tcl_ListObjAppendElement(nullptr,list,Tcl_NewIntObj(value));
  put(result,"normalized_variation_coordinates",list);put(result,"pango_version",str(pangoApi().versionString()));
  put(result,"harfbuzz_version",str(api.version()));put(result,"cairo_version",str(cairo_version_string()));return result;
 }
 std::vector<GxMathVariant> variants(int direction,std::uint32_t requested=~std::uint32_t(0)) {
  if(!math)return {};
  if(requested==~std::uint32_t(0))requested=nominalGlyph;
  GxMathVariant values[128];unsigned count=128;unsigned total=api.variants(hbFont,requested,direction,0,&count,values);
  if(total>128 || count!=total)throw MathFontFailure("Limit","Glyph variant table exceeds128records or was incomplete");
  for(unsigned i=0;i<count;++i)if(values[i].glyph>=glyphs || values[i].advance<0 || values[i].advance>16384*1024)
   throw MathFontFailure("Limit","Glyph variant data exceeds the bounded geometry profile");
  return {values,values+count};
 }
 Tcl_Obj *direction(int direction) {
  auto variantsList=variants(direction);Tcl_Obj *result=Tcl_NewDictObj(),*list=Tcl_NewListObj(0,nullptr);Tcl_IncrRefCount(result);
  try {
  put(result,"variants",list);
  for(auto &value:variantsList){Tcl_Obj *row=Tcl_NewDictObj();put(row,"glyph",Tcl_NewWideIntObj(value.glyph));put(row,"advance",Tcl_NewIntObj(value.advance));Tcl_ListObjAppendElement(nullptr,list,row);}
  list=Tcl_NewListObj(0,nullptr);put(result,"assembly_parts",list);std::int32_t correction=0;
  if(math) {
   GxMathPart values[128];unsigned count=128;unsigned total=api.assembly(hbFont,nominalGlyph,direction,0,&count,values,&correction);
   if(total>128 || count!=total)throw MathFontFailure("Limit","Glyph assembly exceeds128parts or was incomplete");
   for(unsigned i=0;i<count;++i) {
    auto &v=values[i];if(v.glyph>=glyphs || v.start_connector_length<0 || v.start_connector_length>16384*1024 || v.end_connector_length<0 || v.end_connector_length>16384*1024 || v.full_advance<0 || v.full_advance>16384*1024 || (v.flags&~1u))
     throw MathFontFailure("Limit","Glyph assembly data exceeds the bounded profile");
    Tcl_Obj *row=Tcl_NewDictObj();put(row,"glyph",Tcl_NewWideIntObj(v.glyph));put(row,"start_connector_length",Tcl_NewIntObj(v.start_connector_length));
    put(row,"end_connector_length",Tcl_NewIntObj(v.end_connector_length));put(row,"full_advance",Tcl_NewIntObj(v.full_advance));put(row,"flags",Tcl_NewWideIntObj(v.flags));Tcl_ListObjAppendElement(nullptr,list,row);
   }
  }
  auto connector=math?api.overlap(hbFont,direction):0;
  if(correction<-16384*1024 || correction>16384*1024 || connector<0 || connector>16384*1024)
   throw MathFontFailure("Limit","Glyph assembly correction/overlap exceeds the bounded profile");
  put(result,"assembly_italic_correction",Tcl_NewIntObj(correction));put(result,"min_connector_overlap",Tcl_NewIntObj(connector));
  return result; // Owned reference; caller transfers into its result dictionary.
  }catch(...){Tcl_DecrRefCount(result);throw;}
 }
};
int mathFontError(Tcl_Interp *ip,const char *kind,const char *message) {Tcl_SetErrorCode(ip,"GXTXT","Native2D","MathFont",kind,nullptr);return error(ip,message);}
int mathFontInfo(ClientData,Tcl_Interp *ip,int n,Tcl_Obj *const[]) {
 if(n!=1)return mathFontError(ip,"Arguments","Usage: native math_font_info_v1");auto &api=mathFontApi();Tcl_Obj *result=Tcl_NewDictObj();
 put(result,"schema",str("gxtxt.native2d.math_font_capability.v1"));put(result,"available",Tcl_NewBooleanObj(api.available));put(result,"message",str(api.problem.c_str()));
 put(result,"api_version",Tcl_NewIntObj(1));put(result,"max_face_blob_bytes",Tcl_NewIntObj(33554432));put(result,"max_math_table_bytes",Tcl_NewIntObj(8388608));
 put(result,"max_variants",Tcl_NewIntObj(128));put(result,"max_assembly_parts",Tcl_NewIntObj(128));put(result,"max_variation_coordinates",Tcl_NewIntObj(32));
 put(result,"pango_scale",Tcl_NewIntObj(1024));put(result,"pango_version",str(pangoApi().available?pangoApi().versionString():""));
 put(result,"harfbuzz_version",str(api.available?api.version():""));put(result,"mathematical_layout",Tcl_NewBooleanObj(0));Tcl_SetObjResult(ip,result);return TCL_OK;
}
int mathFontInspect(ClientData,Tcl_Interp *ip,int n,Tcl_Obj *const v[]) {
 if(n!=4)return mathFontError(ip,"Arguments","Usage: native math_font_inspect_v1 family pixelSize unicodeScalar");
 if(Tcl_GetCharLength(v[1])>128)return mathFontError(ip,"Limit","Font family exceeds128characters");
 double size;Tcl_WideInt scalar;
 if(Tcl_GetDoubleFromObj(ip,v[2],&size)!=TCL_OK || Tcl_GetWideIntFromObj(ip,v[3],&scalar)!=TCL_OK)return TCL_ERROR;
 if(!std::isfinite(size) || size<1 || size>256 || scalar<0 || scalar>0x10ffff)return mathFontError(ip,"Input","Invalid pixel size or Unicode scalar");
 Tcl_Obj *fields=Tcl_NewDictObj();Tcl_IncrRefCount(fields);put(fields,"family",v[1]);auto family=text(ip,fields,"family");Tcl_DecrRefCount(fields);
 for(unsigned char ch:family)if(ch<32 || ch==127)return mathFontError(ip,"Input","Font family contains control characters");
 for(const char *separator:{"\xc2\x85","\xe2\x80\xa8","\xe2\x80\xa9"})if(family.find(separator)!=std::string::npos)
  return mathFontError(ip,"Input","Font family contains a Unicode paragraph separator");
 if(family.size()>128)return mathFontError(ip,"Limit","Font family exceeds128UTF8bytes");
 auto &api=mathFontApi();if(!api.available)return mathFontError(ip,"Unavailable",api.problem.c_str());
 cairo_surface_t *surface=cairo_image_surface_create(CAIRO_FORMAT_ARGB32,1,1);cairo_t *cr=cairo_create(surface);int status=TCL_OK;
 Tcl_Obj *result=Tcl_NewDictObj();Tcl_IncrRefCount(result);
 try {
  MathFontCapture font(cr,family,size,std::uint32_t(scalar));
  put(result,"schema",str("gxtxt.native2d.math_font_metrics.v1"));put(result,"api_version",Tcl_NewIntObj(1));
  put(result,"requested_family",v[1]);put(result,"requested_pixel_size",Tcl_NewDoubleObj(size));put(result,"unicode_scalar",Tcl_NewWideIntObj(scalar));
  put(result,"actual_description",str(font.description.c_str()));put(result,"context",font.context());put(result,"face_blob_bytes",Tcl_NewWideIntObj(font.blobBytes));
  put(result,"units_per_em",Tcl_NewWideIntObj(font.unitsPerEm));put(result,"glyph_count",Tcl_NewWideIntObj(font.glyphs));put(result,"nominal_glyph",Tcl_NewWideIntObj(font.nominalGlyph));
  put(result,"math_table_present",Tcl_NewBooleanObj(font.math));put(result,"math_table_sha256",str(font.mathSHA.c_str()));put(result,"math_table_bytes",Tcl_NewWideIntObj(font.mathBytes));
  put(result,"coordinate_unit",str("pango_units"));put(result,"pango_scale",Tcl_NewIntObj(1024));Tcl_Obj *constants=Tcl_NewDictObj();put(result,"constants",constants);
  if(font.math)for(int index=0;index<56;++index) {
   auto value=api.constant(font.hbFont,index);bool percent=index==0 || index==1 || index==55;
   if(percent && (value<0 || value>100))throw MathFontFailure("Limit","MATH percentage is outside0..100");
   if(!percent && (value<-16384*1024 || value>16384*1024))throw MathFontFailure("Limit","MATH coordinate exceeds the bounded profile");
   Tcl_Obj *row=Tcl_NewDictObj();put(row,"value",Tcl_NewIntObj(value));put(row,"unit",str(percent?"percent":"pango_units"));put(constants,mathConstantNames[index],row);
  }
  for(auto entry:{std::make_pair("horizontal",4),std::make_pair("vertical",6)}) {
   auto direction=font.direction(entry.second);put(result,entry.first,direction);Tcl_DecrRefCount(direction);
  }
  put(result,"cairo_scaled_font_available",Tcl_NewBooleanObj(font.scaledFont && cairo_scaled_font_status(font.scaledFont)==CAIRO_STATUS_SUCCESS));
  put(result,"mathematical_layout",Tcl_NewBooleanObj(0));Tcl_SetObjResult(ip,result);
 }catch(const MathFontFailure &failure){status=mathFontError(ip,failure.kind,failure.what());}
 catch(const std::exception &failure){status=mathFontError(ip,"Shaping",failure.what());}
 Tcl_DecrRefCount(result);cairo_destroy(cr);cairo_surface_destroy(surface);return status;
}
bool mathFontContextEqual(Tcl_Interp *ip,Tcl_Obj *expected,const MathFontCapture &font) {
 if(!expected || Tcl_GetCharLength(expected)>4096)return false;
 int fields=0,length=0;
 if(Tcl_DictObjSize(ip,expected,&fields)!=TCL_OK || fields!=11 || Tcl_ListObjLength(ip,expected,&length)!=TCL_OK || length!=22)return false;
 Tcl_Obj *actual=font.context();Tcl_IncrRefCount(actual);bool equal=true;
 for(const char *key:{"schema","face_sha256","pango_version","harfbuzz_version","cairo_version"}) {
  auto value=get(ip,expected,key);
  if(!value || Tcl_GetCharLength(value)>128 || text(ip,expected,key)!=text(ip,actual,key))equal=false;
 }
 for(const char *key:{"face_index","hb_scale_x","hb_scale_y","hb_ppem_x","hb_ppem_y"}) {
  auto value=get(ip,expected,key);double requested=0,observed=0;
  if(!value || Tcl_GetDoubleFromObj(ip,value,&requested)!=TCL_OK || Tcl_GetDoubleFromObj(ip,get(ip,actual,key),&observed)!=TCL_OK || !std::isfinite(requested) || requested!=observed)equal=false;
 }
 auto values=get(ip,expected,"normalized_variation_coordinates");int count=0;Tcl_Obj **items=nullptr;
 if(!values || Tcl_ListObjGetElements(ip,values,&count,&items)!=TCL_OK || count!=int(font.coordinates.size()))equal=false;
 else for(int i=0;i<count;++i){double value=0;if(Tcl_GetDoubleFromObj(ip,items[i],&value)!=TCL_OK || !std::isfinite(value) || value!=font.coordinates[i])equal=false;}
 Tcl_DecrRefCount(actual);return equal;
}
struct MathGlyphSelection {
 MathFontCapture *font;std::uint32_t glyph,scalar;int variant,direction,advance=0;bool hasAdvance=false;
 int assemblyPart=-1;
 cairo_text_extents_t extents{};
};
struct MathGlyphFrame {
 struct Entry {std::string family;double size;std::unique_ptr<MathFontCapture> font;};
 std::vector<Entry> fonts;std::size_t remaining=67108864;unsigned glyphs=0;
 MathGlyphSelection resolve(Tcl_Interp *ip,cairo_t *cr,Tcl_Obj *primitive) {
  if(++glyphs>1024)throw MathFontFailure("Limit","A frame admits at most1024MATH glyph primitives");
  auto familyObj=get(ip,primitive,"font_family"),sizeObj=get(ip,primitive,"font_size"),scalarObj=get(ip,primitive,"unicode_scalar"),indexObj=get(ip,primitive,"math_variant_index");
  if(!familyObj || !sizeObj || !scalarObj || !indexObj || Tcl_GetCharLength(familyObj)>128)
   throw MathFontFailure("Input","MATH glyph requires bounded family, size, scalar and variant index");
  double size=0;Tcl_WideInt scalar=0;int variant=0;
  if(Tcl_GetDoubleFromObj(ip,sizeObj,&size)!=TCL_OK || !std::isfinite(size) || size<1 || size>256 ||
     Tcl_GetWideIntFromObj(ip,scalarObj,&scalar)!=TCL_OK || scalar<0 || scalar>0x10ffff ||
     Tcl_GetIntFromObj(ip,indexObj,&variant)!=TCL_OK || variant<-1 || variant>127 ||
     text(ip,primitive,"anchor")!="baseline" || number(ip,primitive,"angle",0)!=0)
   throw MathFontFailure("Input","MATH glyph requires finite size1..256, scalar, variant-1..127 and unrotated baseline anchor");
  mathScalarUTF8(std::uint32_t(scalar));auto family=text(ip,primitive,"font_family");
  if(family.size()>128)throw MathFontFailure("Limit","MATH glyph family exceeds128UTF8bytes");
  for(unsigned char ch:family)if(ch<32 || ch==127)throw MathFontFailure("Input","Font family contains control characters");
  for(const char *separator:{"\xc2\x85","\xe2\x80\xa8","\xe2\x80\xa9"})if(family.find(separator)!=std::string::npos)
   throw MathFontFailure("Input","Font family contains a paragraph separator");
  auto direction=text(ip,primitive,"math_direction");int axis=direction=="vertical"?6:direction=="horizontal"?4:0;
  if(!axis)throw MathFontFailure("Input","MATH direction must be horizontal or vertical");
  auto expected=get(ip,primitive,"font_context");MathFontCapture *font=nullptr;
  for(auto &entry:fonts)if(entry.family==family && entry.size==size && mathFontContextEqual(ip,expected,*entry.font)){font=entry.font.get();break;}
  if(!font) {
   if(fonts.size()>=8)throw MathFontFailure("Limit","A frame admits at most8MATH font captures");
   auto &api=mathFontApi();if(!api.available)throw MathFontFailure("Unavailable",api.problem.c_str());
   auto captured=std::make_unique<MathFontCapture>(cr,family,size,std::uint32_t(scalar),&remaining);
   if(!mathFontContextEqual(ip,expected,*captured))throw MathFontFailure("ContextChanged","Actual font face/scale/variation/runtime differs from the captured context");
   font=captured.get();fonts.push_back(Entry{family,size,std::move(captured)});
  }
  if(!font->math || !font->scaledFont || cairo_scaled_font_status(font->scaledFont)!=CAIRO_STATUS_SUCCESS)
   throw MathFontFailure("Unavailable","The actual font lacks MATH data or a valid Cairo scaled font");
  std::uint32_t nominal=0;
  if(!font->api.nominal(font->hbFont,std::uint32_t(scalar),&nominal) || nominal>=font->glyphs)
   throw MathFontFailure("Unavailable","The captured actual face lacks the requested nominal glyph");
  MathGlyphSelection selection{font,nominal,std::uint32_t(scalar),variant,axis};
  auto partObj=get(ip,primitive,"math_assembly_part_index");
  if(partObj) {
   int part=-1;
   if(variant!=-1 || Tcl_GetIntFromObj(ip,partObj,&part)!=TCL_OK || part<0 || part>127)
    throw MathFontFailure("Input","Assembly part requires variant-1 and an exact part index0..127");
   GxMathPart parts[128];unsigned count=128;std::int32_t correction=0;
   unsigned total=font->api.assembly(font->hbFont,nominal,axis,0,&count,parts,&correction);
   if(total>128 || count!=total || unsigned(part)>=count)
    throw MathFontFailure("Unavailable","The captured font has no requested MATH assembly part");
   for(unsigned i=0;i<count;++i) {
    const auto &p=parts[i];
    if(p.glyph>=font->glyphs || p.start_connector_length<0 || p.start_connector_length>16384*1024 ||
       p.end_connector_length<0 || p.end_connector_length>16384*1024 || p.full_advance<=0 ||
       p.full_advance>16384*1024 || (p.flags&~1u))
     throw MathFontFailure("Limit","Actual MATH assembly data exceeds its bounded profile");
   }
   selection.glyph=parts[part].glyph;selection.advance=parts[part].full_advance;
   selection.hasAdvance=true;selection.assemblyPart=part;
  } else if(variant>=0) {
   auto values=font->variants(axis,nominal);
   if(unsigned(variant)>=values.size())throw MathFontFailure("Unavailable","Requested MATH size variant does not exist; no substitute is drawn");
   selection.glyph=values[variant].glyph;selection.advance=values[variant].advance;selection.hasAdvance=true;
  }
  cairo_glyph_t glyph{selection.glyph,0,0};cairo_scaled_font_glyph_extents(font->scaledFont,&glyph,1,&selection.extents);
  auto &e=selection.extents;
  for(double value:{e.x_bearing,e.y_bearing,e.width,e.height,e.x_advance,e.y_advance})if(!std::isfinite(value) || value<-16384 || value>16384)
   throw MathFontFailure("Limit","Actual glyph bounds exceed the bounded pixel profile");
  return selection;
 }
};
int mathGlyphPaint(Tcl_Interp *ip,cairo_t *cr,Tcl_Obj *primitive,double x,double y,MathGlyphFrame &frame) {
 try {
  if(std::abs(x)>1000000 || std::abs(y)>1000000)throw MathFontFailure("Limit","MATH glyph baseline exceeds the pixel-position bound");
  auto glyph=frame.resolve(ip,cr,primitive);cairo_set_scaled_font(cr,glyph.font->scaledFont);
  cairo_glyph_t placed{glyph.glyph,x,y};cairo_show_glyphs(cr,&placed,1);
  if(cairo_status(cr)!=CAIRO_STATUS_SUCCESS)throw MathFontFailure("Unavailable","Cairo refused the captured MATH glyph");
  return TCL_OK;
 }catch(const MathFontFailure &failure){return mathFontError(ip,failure.kind,failure.what());}
 catch(const std::exception &failure){return mathFontError(ip,"Shaping",failure.what());}
}
int mathGlyphMeasure(ClientData data,Tcl_Interp *ip,int n,Tcl_Obj *const v[]) {
 const bool part=data!=nullptr;
 if(n!=7)return mathFontError(ip,"Arguments",part?
  "Usage: native math_glyph_part_metrics_v1 family pixelSize unicodeScalar partIndex direction expectedFontContext":
  "Usage: native math_glyph_metrics_v1 family pixelSize unicodeScalar variantIndex direction expectedFontContext");
 Tcl_Obj *primitive=Tcl_NewDictObj();Tcl_IncrRefCount(primitive);
 const char *keys[]={"","font_family","font_size","unicode_scalar","math_variant_index","math_direction","font_context"};
 for(int index=1;index<7;++index)put(primitive,keys[index],v[index]);
 if(part){put(primitive,"math_variant_index",Tcl_NewIntObj(-1));put(primitive,"math_assembly_part_index",v[4]);}
 put(primitive,"anchor",str("baseline"));cairo_surface_t *surface=cairo_image_surface_create(CAIRO_FORMAT_ARGB32,1,1);cairo_t *cr=cairo_create(surface);int status=TCL_OK;
 try {
  MathGlyphFrame frame;auto glyph=frame.resolve(ip,cr,primitive);Tcl_Obj *result=Tcl_NewDictObj();
  put(result,"schema",str(part?"gxtxt.native2d.math_glyph_part_metrics.v1":"gxtxt.native2d.math_glyph_metrics.v1"));put(result,"api_version",Tcl_NewIntObj(1));put(result,"context",glyph.font->context());
  put(result,"unicode_scalar",Tcl_NewWideIntObj(glyph.scalar));put(result,"glyph",Tcl_NewWideIntObj(glyph.glyph));put(result,"variant_index",Tcl_NewIntObj(glyph.variant));
  if(part)put(result,"assembly_part_index",Tcl_NewIntObj(glyph.assemblyPart));
  put(result,"direction",str(glyph.direction==6?"vertical":"horizontal"));put(result,"variant_advance_available",Tcl_NewBooleanObj(glyph.hasAdvance));
  put(result,"variant_advance_pango",Tcl_NewIntObj(glyph.advance));put(result,"pango_scale",Tcl_NewIntObj(1024));put(result,"bounds_unit",str("pixels"));
  put(result,"bounds_origin",str("glyph_baseline"));put(result,"axis_y",str("down"));Tcl_Obj *bounds=Tcl_NewDictObj();
  auto &e=glyph.extents;put(bounds,"x_bearing",Tcl_NewDoubleObj(e.x_bearing));put(bounds,"y_bearing",Tcl_NewDoubleObj(e.y_bearing));
  put(bounds,"width",Tcl_NewDoubleObj(e.width));put(bounds,"height",Tcl_NewDoubleObj(e.height));put(bounds,"x_advance",Tcl_NewDoubleObj(e.x_advance));put(bounds,"y_advance",Tcl_NewDoubleObj(e.y_advance));
  put(result,"bounds",bounds);Tcl_SetObjResult(ip,result);
 }catch(const MathFontFailure &failure){status=mathFontError(ip,failure.kind,failure.what());}
 catch(const std::exception &failure){status=mathFontError(ip,"Shaping",failure.what());}
 Tcl_DecrRefCount(primitive);cairo_destroy(cr);cairo_surface_destroy(surface);return status;
}
