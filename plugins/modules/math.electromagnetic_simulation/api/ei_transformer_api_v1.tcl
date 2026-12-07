# SPDX-License-Identifier: GPL-3.0-only
# The framework host owns this service and supplies session-scoped geometry.
if {![llength [info commands ::GX::EMTransformer::apiInfo]]} {
    error {The EI transformer service requires the matching GX-TXT CORE micropatch.}
}
