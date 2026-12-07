// SPDX-License-Identifier: GPL-3.0-only
#pragma once

const Object &mechanicalCatalog() {
    // GX-TXT nominal mechanical profiles. Vendor-neutral dimensions and physical
    // values carry their engineering provenance and can be overridden per instance.
    static const Object catalog=parse(R"json({
        "version":1,
        "materials":{
          "steel":{"label":"Carbon steel","color":"#73818c","conductive":true,"conductivity_s_m":6000000,"source":"Nominal reference at room temperature. Magnetic properties depend on alloy and treatment."},
          "aluminium":{"label":"Aluminium alloy","color":"#a8b6bd","conductive":true,"conductivity_s_m":25000000,"relative_permeability":1,"source":"Nominal engineering estimate for an aluminium alloy."},
          "brass":{"label":"Nickel-plated brass","color":"#a78d57","conductive":true,"conductivity_s_m":16000000,"relative_permeability":1,"source":"Nominal brass substrate, plating and contact resistance unspecified."},
          "epdm":{"label":"EPDM rubber","color":"#323943","conductive":false,"source":"Nominal insulating grommet material, compound unspecified."},
          "polyamide":{"label":"Polyamide","color":"#d4cbb0","conductive":false,"source":"Nominal insulating accessory material, grade unspecified."},
          "ptfe":{"label":"PTFE","color":"#ede8d7","conductive":false,"source":"Nominal insulating reference material."},
          "silicone":{"label":"Silicone rubber","color":"#376b75","conductive":false,"source":"Nominal insulating accessory material, compound unspecified."}
        },
        "accessories":{
          "grommet-6":{"label":"Rubber grommet · 6 mm bore","family":"Grommet","style":"ring","material":"epdm","bore_mm":6,"seat_mm":9,"outside_mm":12,"depth_mm":5},
          "grommet-10":{"label":"Rubber grommet · 10 mm bore","family":"Grommet","style":"ring","material":"epdm","bore_mm":10,"seat_mm":14,"outside_mm":18,"depth_mm":6},
          "grommet-16":{"label":"Rubber grommet · 16 mm bore","family":"Grommet","style":"ring","material":"epdm","bore_mm":16,"seat_mm":21,"outside_mm":27,"depth_mm":8},
          "bushing-5":{"label":"Snap-in bushing · 5 mm bore","family":"Bushing","style":"ring","material":"polyamide","bore_mm":5,"seat_mm":8,"outside_mm":11,"depth_mm":6},
          "bushing-12":{"label":"Snap-in bushing · 12 mm bore","family":"Bushing","style":"ring","material":"polyamide","bore_mm":12,"seat_mm":16,"outside_mm":21,"depth_mm":7},
          "gland-m12":{"label":"Insulating gland · M12 envelope","family":"Gland","style":"gland","material":"polyamide","bore_mm":6,"seat_mm":12,"outside_mm":17,"depth_mm":23},
          "gland-m16":{"label":"Insulating gland · M16 envelope","family":"Gland","style":"gland","material":"polyamide","bore_mm":9,"seat_mm":16,"outside_mm":22,"depth_mm":25},
          "emc-gland-m16":{"label":"Conductive shield gland · M16 envelope","family":"Shield gland","style":"gland","material":"brass","bore_mm":9,"seat_mm":16,"outside_mm":22,"depth_mm":24},
          "emc-gland-m20":{"label":"Conductive shield gland · M20 envelope","family":"Shield gland","style":"gland","material":"brass","bore_mm":13,"seat_mm":20,"outside_mm":27,"depth_mm":29},
          "feedthrough-8":{"label":"Panel feed-through · 8 mm bore","family":"Feed-through","style":"gland","material":"ptfe","bore_mm":8,"seat_mm":13,"outside_mm":18,"depth_mm":14},
          "binding-post-8":{"label":"Insulated binding feed-through · 8 mm mount","family":"Feed-through","style":"binding","material":"polyamide","bore_mm":4,"seat_mm":8,"outside_mm":12,"depth_mm":9},
          "sleeve-18":{"label":"Flexible sleeve · 18 mm bore","family":"Feed-through","style":"ring","material":"silicone","bore_mm":18,"seat_mm":23,"outside_mm":30,"depth_mm":14},
          "clip-5":{"label":"Single-wire P-clip · 5 mm","family":"Clip","style":"clip","material":"polyamide","bore_mm":5,"outside_mm":8,"depth_mm":7,"mount_pitch_mm":9,"mount_diameter_mm":3.2},
          "clip-9":{"label":"Panel P-clip · 9 mm","family":"Clip","style":"clip","material":"steel","bore_mm":9,"outside_mm":12,"depth_mm":10,"mount_pitch_mm":13,"mount_diameter_mm":4.3},
          "clamp-12":{"label":"Two-screw saddle clamp · 12 mm","family":"Clamp","style":"saddle","material":"polyamide","bore_mm":12,"outside_mm":17,"depth_mm":11,"mount_pitch_mm":24,"mount_diameter_mm":3.2},
          "clamp-20":{"label":"Two-screw saddle clamp · 20 mm","family":"Clamp","style":"saddle","material":"aluminium","bore_mm":20,"outside_mm":25,"depth_mm":14,"mount_pitch_mm":34,"mount_diameter_mm":4.3},
          "tie-8":{"label":"Cable tie and mounting base · 8 mm","family":"Tie","style":"tie","material":"polyamide","bore_mm":8,"outside_mm":10,"depth_mm":3,"mount_pitch_mm":12,"mount_diameter_mm":3.2},
          "tie-16":{"label":"Cable tie and mounting base · 16 mm","family":"Tie","style":"tie","material":"polyamide","bore_mm":16,"outside_mm":18,"depth_mm":5,"mount_pitch_mm":20,"mount_diameter_mm":4.3},
          "support-25":{"label":"Large bundle cradle · 25 mm","family":"Support","style":"saddle","material":"polyamide","bore_mm":25,"outside_mm":31,"depth_mm":15,"mount_pitch_mm":42,"mount_diameter_mm":4.3}
        }
    })json"_ba);
    return catalog;
}

double mechanicalNumber(const Object &p,const String &key,double low,double high,double defaultNumber) {
    return p.contains(key) ? GXCable::real(p.value(key),key,low,high) : defaultNumber;
}
QPolygonF openingOutline(const Object &p) {
    const double w=p.value(u"width_mm"_s).toDouble()/2,h=p.value(u"height_mm"_s).toDouble()/2;
    const auto shape=s(p,u"shape"_s);
    QPolygonF polygon;
    if(shape==u"rectangle") polygon={{-w,-h},{w,-h},{w,h},{-w,h}};
    else for(int i=0;i<64;++i) {
        const double a=2*std::numbers::pi*i/64,sn=std::sin(a),c=std::cos(a);
        const double shoulder=shape==u"slot"?std::max(0.,w-h):0.;
        polygon.append({shoulder*std::copysign(1.,std::abs(c)<1e-14?(i==16?1.:-1.):c)+(w-shoulder)*c,h*sn});
        // A capsule has two straight flanks joining the semicircles.
        if(shoulder>0&&(i==16||i==48)) polygon.append({i==16?-shoulder:shoulder,h*sn});
    }
    const double angle=p.value(u"angle_deg"_s).toDouble()*std::numbers::pi/180.;
    const double c=std::cos(angle),sn=std::sin(angle);
    for(auto &v:polygon) v={v.x()*c-v.y()*sn+p.value(u"x_mm"_s).toDouble(),
                           v.x()*sn+v.y()*c+p.value(u"y_mm"_s).toDouble()};
    return polygon;
}
void validateMechanical(const Object &o,const QHash<String,Object> &objects) {
    const auto kind=s(o,u"kind"_s),parent=s(o,u"parent"_s);
    const auto p=o.value(u"mechanical"_s).toObject();
    const auto material=s(p,u"material"_s);
    const auto materials=mechanicalCatalog().value(u"materials"_s).toObject();
    if(!material.isEmpty()&&!materials.contains(material))fail(u"Choose a material from the mechanical library."_s);
    if(p.contains(u"conductivity_s_m"_s))mechanicalNumber(p,u"conductivity_s_m"_s,0,1e9,0);
    if(p.contains(u"relative_permeability"_s))mechanicalNumber(p,u"relative_permeability"_s,.001,1e7,0);
    if(kind==u"panel") {
        for(const auto &key:{u"width_mm"_s,u"height_mm"_s,u"thickness_mm"_s})
            GXCable::real(p.value(key),key,.1,key==u"thickness_mm"?100.:10000.);
        if(material.isEmpty())fail(u"Choose a panel material."_s);
    } else if(kind==u"opening") {
        if(s(objects.value(parent),u"kind"_s)!=u"panel")fail(u"An opening requires an editable panel."_s);
        if(!QStringList{u"round"_s,u"rectangle"_s,u"slot"_s}.contains(s(p,u"shape"_s)))fail(u"Choose round, rectangle or slot."_s);
        for(const auto &key:{u"x_mm"_s,u"y_mm"_s})GXCable::real(p.value(key),key,0,10000);
        for(const auto &key:{u"width_mm"_s,u"height_mm"_s})GXCable::real(p.value(key),key,.1,10000.);
        const double w=p.value(u"width_mm"_s).toDouble(),h=p.value(u"height_mm"_s).toDouble();
        if(s(p,u"shape"_s)==u"round"&&std::abs(w-h)>1e-8)fail(u"A round opening needs one diameter."_s);
        if(s(p,u"shape"_s)==u"slot"&&w<h)fail(u"Slot length must be at least its width. Use rotation to set its direction."_s);
        mechanicalNumber(p,u"angle_deg"_s,-360,360,0);
        const auto bounds=openingOutline(p).boundingRect();
        const auto panel=objects.value(parent).value(u"mechanical"_s).toObject();
        if(bounds.left()<=0||bounds.top()<=0||bounds.right()>=panel.value(u"width_mm"_s).toDouble()||
           bounds.bottom()>=panel.value(u"height_mm"_s).toDouble())
            fail(u"The opening must fit inside the panel boundary."_s);
    } else if(kind==u"accessory") {
        if (s(o,u"resource"_s).isEmpty()) {
            const auto accessory=mechanicalCatalog().value(u"accessories"_s).toObject().value(s(p,u"profile"_s)).toObject();
            if(accessory.isEmpty())fail(u"Choose an accessory from the mechanical library."_s);
            const auto style=s(accessory,u"style"_s);
            if((style==u"ring"||style==u"gland"||style==u"binding")&&s(objects.value(parent),u"kind"_s)!=u"opening")
                fail(u"A grommet, gland or feed-through requires an opening."_s);
        } else if (parent==s(o,u"id"_s) || s(objects.value(parent),u"kind"_s)==u"cable") {
            fail(u"Select a structural mounting parent for the mechanical component."_s);
        }
        for(const auto &key:{u"x_mm"_s,u"y_mm"_s,u"z_mm"_s})mechanicalNumber(p,key,-1e6,1e6,0);
        for(const auto &key:{u"angle_deg"_s,u"tilt_x_deg"_s,u"tilt_y_deg"_s})
            mechanicalNumber(p,key,-360,360,0);
        if(p.contains(u"contact_resistance_k_w"_s))
            mechanicalNumber(p,u"contact_resistance_k_w"_s,0,1e7,0);
    } else fail(u"Unknown mechanical assembly object."_s);
}
