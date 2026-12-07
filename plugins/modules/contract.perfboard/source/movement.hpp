// SPDX-License-Identifier: GPL-3.0-only
#pragma once

namespace perf {

class ComponentMove {
    const Model &model;
    QString reference;
    Object part;
    QList<Hole> original;
    QSet<int> occupied;
    QSet<int> fixedEndpoints;
    QHash<int,QSet<int>> flexibleEndpoints;
    const Board *board{};
    int pin{};
    int rotation{};
    bool moveLead{};
    double minimum{}, maximum{};

public:
    ComponentMove(const Model &source, const Object &request):model(source),reference(identity(request,u"id"_s)) {
        for(const auto &row:array(model.data,u"parts"_s)) {
            const auto candidate=row.toObject();
            if(text(candidate,u"id"_s)==reference) part=candidate;
            else for(const auto &hole:model.terminals(candidate)) occupied.insert(hole.node);
        }
        if(part.isEmpty()) fail(u"Select a placed component."_s);
        original=model.terminals(part);
        board=&model.boards[original.first().board];
        if(request.contains(u"rotation"_s)) rotation=integer(request,u"rotation"_s,-1,1);
        const auto terminal=text(request,u"pin"_s);
        if(!terminal.isEmpty()) {
            const auto terminals=array(part,u"terminals"_s);
            while(pin<terminals.size()&&text(terminals[pin].toObject(),u"pin"_s)!=terminal) ++pin;
            if(pin==terminals.size()) fail(u"The selected terminal no longer exists."_s);
        }
        const auto mount=part.value(u"mount"_s).toObject();
        const auto mode=text(mount,u"mode"_s);
        // Only a flexible two-terminal package permits moving one pin alone.
        // Fixed packages and multi-pin patterns translate as a whole.
        moveLead=!rotation&&!terminal.isEmpty()&&original.size()==2&&(mode==u"pair"||mode==u"formed");
        if(moveLead) {
            if(mode==u"pair") {
                minimum=number(mount,u"minimum_span_mm"_s,0.,80.);
                maximum=number(mount,u"maximum_span_mm"_s,minimum,80.);
            } else {
                const auto terminals=array(part,u"terminals"_s);
                const auto a=vector(terminals[0].toObject().value(u"position_mm"_s));
                const auto b=vector(terminals[1].toObject().value(u"position_mm"_s));
                const auto nominal=std::hypot(a[0]-b[0],a[1]-b[1]);
                const auto spread=number(mount,u"lead_spread_mm"_s,0.,6.);
                minimum=std::max(number(part,u"lead_mm"_s,.12,2.4),nominal-2*spread);
                maximum=nominal+2*spread;
            }
        }
        for(const auto &row:array(model.data,u"links"_s)) {
            const auto edge=row.toObject();
            const auto kind=text(edge,u"kind"_s);
            const auto a=model.hole(text(edge,u"a"_s)).node,b=model.hole(text(edge,u"b"_s)).node;
            if(kind==u"solder"||kind==u"bare") {fixedEndpoints.insert(a);fixedEndpoints.insert(b);}
            else {flexibleEndpoints[a].insert(b);flexibleEndpoints[b].insert(a);}
        }
    }

    QList<int> destinations(int anchor) const {
        const auto col=[&](int i){return i%board->columns;};
        const auto row=[&](int i){return i/board->columns;};
        const auto source=original[pin].index;
        const int offset=model.offset[original.first().board];
        if((!rotation&&anchor==source) || anchor<0 || anchor>=board->rows*board->columns) return {};
        const int dx=col(anchor)-col(source),dy=row(anchor)-row(source);
        if(moveLead) {
            const int other=original[1-pin].index;
            const double span=std::hypot(col(anchor)-col(other),row(anchor)-row(other))*board->pitch;
            if(span<minimum-1e-6||span>maximum+1e-6||anchor==other) return {};
        }
        QList<int> result;
        QHash<int,int> mapped;
        for(qsizetype i=0;i<original.size();++i) {
            const auto h=original[i];
            int x=col(h.index),y=row(h.index);
            if(rotation) {
                // A quarter turn preserves pin spacing exactly on the board
                // lattice. The selected lead remains the stationary pivot.
                const int u=x-col(source),v=y-row(source);
                x=col(source)-rotation*v;
                y=row(source)+rotation*u;
            } else if(!moveLead||i==pin) {
                x+=dx;y+=dy;
            }
            if(x<0||x>=board->columns||y<0||y>=board->rows) return {};
            const int target=board->cell(y,x);
            if(board->mount.contains(target)||occupied.contains(offset+target)||
               (target!=h.index&&fixedEndpoints.contains(h.node))) return {};
            mapped.insert(h.node,offset+target);
            result.append(target);
        }
        // A flexible link follows both of its relocated endpoints. Reject
        // layouts that would collapse a link onto a single hole.
        for(auto it=mapped.cbegin();it!=mapped.cend();++it) {
            for(const auto neighbor:flexibleEndpoints.value(it.key()))
                if(it.value()==mapped.value(neighbor,neighbor)) return {};
        }
        return result;
    }

    Object options() const {
        Array holes;
        for(int i=0;i<board->rows*board->columns;++i)
            if(!destinations(i).isEmpty()) holes.append(model.key(original.first().board,i));
        const auto terminals=array(part,u"terminals"_s);
        return {{u"eligible"_s,holes},{u"pin"_s,text(terminals[pin].toObject(),u"pin"_s)},
            {u"mode"_s,moveLead?u"lead"_s:u"component"_s}};
    }

    Object apply(const QString &target) const {
        const auto h=rotation?original[pin]:model.hole(target);
        if(h.board!=original.first().board) fail(u"Choose a highlighted hole on the original board."_s);
        const auto positions=destinations(h.index);
        if(positions.isEmpty()) {
            if(rotation) fail(u"This turn is blocked by an occupied hole, a board edge or a rigid connection."_s);
            fail(u"Choose a highlighted destination that clears parts, board edges and rigid connections."_s);
        }
        if(rotation&&original.size()==1) fail(u"A single-terminal placement has no pin pattern to rotate."_s);
        QHash<QString,QString> relocated;
        auto terminals=array(part,u"terminals"_s);
        for(qsizetype i=0;i<terminals.size();++i) {
            auto terminal=terminals[i].toObject();
            const auto key=model.key(h.board,positions[i]);
            if(positions[i]!=original[i].index) relocated.insert(model.canonical(original[i]),key);
            terminal.insert(u"hole"_s,key);terminals.replace(i,terminal);
        }
        auto graph=model.data;
        auto parts=array(graph,u"parts"_s);
        for(qsizetype i=0;i<parts.size();++i) if(text(parts[i].toObject(),u"id"_s)==reference) {
            auto replacement=part;
            replacement.insert(u"terminals"_s,terminals);
            parts.replace(i,replacement);break;
        }
        auto links=array(graph,u"links"_s);
        // Follow the pin with flexible wiring. Explicit intermediate routing
        // points and pad-level strip cuts/labels retain their own coordinates.
        for(qsizetype i=0;i<links.size();++i) {
            auto edge=links[i].toObject();
            for(const auto &field:{u"a"_s,u"b"_s}) {
                const auto key=model.canonical(model.hole(text(edge,field)));
                if(relocated.contains(key)) edge.insert(field,relocated.value(key));
            }
            links.replace(i,edge);
        }
        graph.insert(u"parts"_s,parts);graph.insert(u"links"_s,links);
        return Model(graph).data;
    }
};
}
