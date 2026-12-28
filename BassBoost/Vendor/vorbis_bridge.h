// Bridging header exposing the libvorbis C API from the `vorbis` binary
// framework without importing its framework module (whose public headers omit
// the libogg headers). The bundled copies under Vendor/vorbis/include and
// Vendor/ogg/include mirror the upstream 1.3.7 headers for the declared API.
#ifndef BASSBOOST_VORBIS_BRIDGE_H
#define BASSBOOST_VORBIS_BRIDGE_H

#define OV_EXCLUDE_STATIC_CALLBACKS 1
#include <vorbis/vorbisfile.h>

#endif
