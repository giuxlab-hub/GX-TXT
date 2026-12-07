// SPDX-License-Identifier: GPL-3.0-only
// Workspace events convey logical commands. The admitted model service owns
// the canonical Session and the declared viewport.
namespace {
struct Command {unsigned component; const char* action;};
constexpr unsigned viewport = 1;
constexpr Command commands[] = {
    {7, "new"},
    {10, "demo"},
    {8, "choose_dataset"},
    {9, "save"},
    {37, "preset"},
    {19, "board_settings"},
    {31, "board"},
    {32, "remove_board"},
    {35, "stack"},
    {54, "wire"},
    {55, "remove_wire"},
    {60, "cut"},
    {59, "net"},
    {61, "check"},
    {62, "netlist"},
    {39, "assembly"},
    {11, "top"},
    {12, "bottom"},
    {13, "fit_board"},
    {68, "bare_catalog"},
    {69, "bare_load"},
    {70, "bare_preview"},
    {71, "bare_save"},
    {72, "bare_use"},
    {87, "bare_color"},
    {73, "show_layout"},
    {89, "palette_toggle"},
    {93, "move_component"},
    {94, "move_terminal"},
    {95, "clear_selection"},
    {96, "rotate_counterclockwise"},
    {109, "netlist_assign"},
    {110, "netlist_clear"},
    {114, "netlist_palette_r"},
    {115, "netlist_palette_c"},
    {116, "netlist_palette_d"},
    {117, "netlist_palette_l"},
    {118, "netlist_palette_q"},
    {119, "netlist_palette_ic"},
    {120, "netlist_palette_adapter"},
    {125, "netlist_add"},
    {128, "netlist_connect_focus"},
    {135, "netlist_net_focus"},
    {139, "associate_selected_part"},
    {140, "remove_selected_part"},
    {141, "open_perfboard"},
    {142, "netlist_place"},
    {143, "rotate_clockwise"},
    {144, "palette_cancel"},
};
}
void on_event(gx::Host& host, gx::State&, const gx::Event& event) {
    if (event.kind == gx::EventKind::open) {
        host.workbench_command(viewport, "ready");
    } else if (event.kind == gx::EventKind::changed) {
        if (event.component == 90) host.workbench_command(viewport, "placement_board");
        else if (event.component == 131) host.workbench_command(viewport, "netlist_net_page");
        else if (event.component == 134) host.workbench_command(viewport, "netlist_net_commit");
        else if (event.component == 126) host.workbench_command(viewport, "netlist_connect_commit");
        else if (event.component == 121) host.workbench_command(viewport, "netlist_palette_preview");
        else if (event.component == 41) host.workbench_command(viewport, "netlist_select");
    } else if (event.kind == gx::EventKind::invoke) {
        for (const auto& command : commands) {
            if (command.component != event.component) continue;
            host.workbench_command(viewport, command.action);
            break;
        }
    }
}
