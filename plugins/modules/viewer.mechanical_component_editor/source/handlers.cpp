// SPDX-License-Identifier: GPL-3.0-only
// Actions enter the retained model through its declared native viewport.
void on_event(gx::Host& host, gx::State& state, const gx::Event& event) {
    constexpr unsigned viewport = 1;
    if (event.kind == gx::EventKind::open) {
        host.workbench_command(viewport, "ready");
    } else if (event.kind == gx::EventKind::invoke) {
        switch (event.component) {
        case 2: host.workbench_command(viewport, "new"); break;
        case 3: host.workbench_command(viewport, "open"); break;
        case 4: host.workbench_command(viewport, "apply"); break;
        case 5: host.workbench_command(viewport, "save"); break;
        case 6: host.workbench_command(viewport, "update"); break;
        case 7: host.workbench_command(viewport, "fit"); break;
        case 8: host.workbench_command(viewport, "export"); break;
        case 29: host.workbench_command(viewport, "edit_material"); break;
        default: return;
        }
    } else {
        return;
    }
    ++state.counter;
}
