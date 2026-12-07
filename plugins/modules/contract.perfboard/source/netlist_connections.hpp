// SPDX-License-Identifier: GPL-3.0-only
#pragma once
#include "model.hpp"

namespace perf {
struct NetlistContact {
    QString component;
    QString id;
    QString pin;
    QString node;
};

struct NetlistPartContacts {
    QString reference;
    bool interchangeable;
    QList<NetlistContact> terminals;
};

inline Object planNetlistBranches(const Object &request) {
    QHash<QString, NetlistContact> contacts;
    QHash<QString, QSet<QString>> aliases;
    QHash<QString, NetlistPartContacts> parts;
    for (const auto &entry : array(request, u"components"_s)) {
        const auto component=entry.toObject();
        const auto id=text(component,u"id"_s);
        NetlistPartContacts part{text(component,u"reference"_s),
            component.value(u"interchangeable"_s).toBool(),{}};
        for (const auto &alias : array(component,u"aliases"_s))
            aliases[alias.toString().toCaseFolded()].insert(id);
        for (const auto &entry : array(component,u"terminals"_s)) {
            const auto payload=entry.toObject();
            NetlistContact terminal{id,text(payload,u"id"_s),text(payload,u"pin"_s),text(payload,u"node_id"_s)};
            contacts.insert(terminal.id,terminal);
            part.terminals.append(std::move(terminal));
        }
        parts.insert(id,std::move(part));
    }
    const auto anchorId=text(request,u"anchor"_s);
    const auto input=text(request,u"branches"_s);
    if (!contacts.contains(anchorId)) fail(u"Select a current terminal to start a connection."_s);
    if (input.size()>1024) fail(u"Use at most 1024 characters for one connection edit."_s);

    const auto anchor=contacts.value(anchorId);
    QSet<QString> draftNodes;
    for (const auto &draft : array(request,u"draft_nodes"_s)) draftNodes.insert(draft.toString());
    auto node=anchor.node;
    QSet<QString> merged;
    QSet<QString> implicit;
    QList<NetlistContact> attached{anchor};
    QSet<QString> accepted{anchorId};
    auto append=[&](const NetlistContact &terminal) {
        if (accepted.contains(terminal.id)) return;
        if (!terminal.node.isEmpty() && terminal.node!=node) {
            if (node.isEmpty()) {
                node=terminal.node;
            } else if (draftNodes.contains(terminal.node)) {
                merged.insert(terminal.node);
            } else if (draftNodes.contains(node)) {
                merged.insert(node);
                node=terminal.node;
            } else {
                fail(u"Those pins already belong to different source nodes. Choose an unconnected pin or a pin on this node."_s);
            }
        }
        accepted.insert(terminal.id);
        attached.append(terminal);
    };
    // Explicit pins establish the node before interchangeable pins are
    // resolved, so the order of tokens in a batch cannot change the wiring.
    for (const auto &entry : input.split(u',')) {
        const auto token=entry.trimmed();
        if (token.isEmpty()) {
            fail(u"Enter a component reference or a reference and pin, such as R2 or U3:1. Separate branches with commas."_s);
        }
        const auto separator=token.lastIndexOf(u':');
        const auto reference=separator<0 ? token : token.left(separator).trimmed();
        const auto matches=aliases.value(reference.toCaseFolded());
        if (matches.isEmpty()) fail(u"Component '%1' was not found in the working netlist."_s.arg(reference));
        if (matches.size()>1) fail(u"Reference '%1' occurs on more than one sheet. Include the sheet shown in Components."_s.arg(reference));
        const auto &part=parts[*matches.begin()];
        if (separator<0) {
            if (!part.interchangeable || part.terminals.size()!=2)
                fail(u"Specify a pin for %1, for example %1:1."_s.arg(part.reference));
            implicit.insert(*matches.begin());
            continue;
        }
        const auto pin=token.mid(separator+1).trimmed();
        const auto match=std::find_if(part.terminals.cbegin(),part.terminals.cend(),
            [&](const auto &terminal){return terminal.pin.compare(pin,Qt::CaseInsensitive)==0;});
        const auto matching=std::count_if(part.terminals.cbegin(),part.terminals.cend(),
            [&](const auto &terminal){return terminal.pin.compare(pin,Qt::CaseInsensitive)==0;});
        if (matching!=1) fail(u"Enter a unique pin from %1's terminal list. '%2' did not identify one pin."_s.arg(part.reference,pin));
        if (match->id==anchorId) fail(u"Choose another terminal. %1:%2 is the selected pin."_s.arg(part.reference,pin));
        append(*match);
    }
    auto implicitOrder=implicit.values();
    std::sort(implicitOrder.begin(),implicitOrder.end());
    for (const auto &id : implicitOrder) {
        const auto &part=parts[id];
        const auto sameBranch=[&](const NetlistContact &terminal) {
            return terminal.id!=anchorId && (accepted.contains(terminal.id) ||
                (!node.isEmpty() && terminal.node==node) || merged.contains(terminal.node));
        };
        if (const auto existing=std::find_if(part.terminals.cbegin(),part.terminals.cend(),sameBranch);
            existing!=part.terminals.cend()) {
            append(*existing);
            continue;
        }
        const auto available=std::find_if(part.terminals.cbegin(),part.terminals.cend(),[&](const auto &terminal) {
            return terminal.id!=anchorId && terminal.node.isEmpty();
        });
        if (available==part.terminals.cend())
            fail(u"%1 has no free interchangeable pin. Specify the pin number to identify its existing node."_s.arg(part.reference));
        append(*available);
    }

    Array newContacts;
    for (const auto &terminal : attached) {
        if (terminal.node.isEmpty()) {
            newContacts.append(Object{{u"terminal_id"_s,terminal.id},{u"component_id"_s,terminal.component}});
        }
    }
    auto mergedOrder=merged.values();
    std::sort(mergedOrder.begin(),mergedOrder.end());
    Array mergedDrafts;
    for (const auto &draft : mergedOrder) mergedDrafts.append(draft);
    return {{u"node_id"_s,node},{u"new_contacts"_s,newContacts},{u"merged_drafts"_s,mergedDrafts}};
}
}
