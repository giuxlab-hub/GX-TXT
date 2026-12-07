// SPDX-License-Identifier: GPL-3.0-only
// Catalog reads and native artifacts are owned by the retained-model service.
void on_event(gx::Host& host, gx::State& state, const gx::Event& event) {
    constexpr unsigned viewport = 1;
    if (event.kind == gx::EventKind::open) {
        host.workbench_command(viewport, "refresh");
    } else if (event.kind == gx::EventKind::invoke && event.component == 3) {
        host.workbench_command(viewport, "refresh");
    } else if (event.kind == gx::EventKind::invoke && event.component == 5) {
        host.workbench_command(viewport, "inspect");
    } else {
        return;
    }
    ++state.counter;
}
