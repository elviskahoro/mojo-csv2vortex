#pragma once
/* SPDX-License-Identifier: MIT */
/* Stable C ABI for Mojo FFI — CSV → Vortex via Arrow C++ + Quixote C++. */

#ifndef VEX_CAPI_H
#define VEX_CAPI_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Write CSV at input_csv to tmp_vortex (Quixote atomic write semantics on path).
 * overwrite: non-zero allows replacing an existing tmp path if Quixote sees it.
 * err_buf: optional; truncated, always null-terminated when err_buf_len > 0.
 * Returns 0 on success, non-zero on failure. */
int vex_convert_csv(const char* input_csv, const char* tmp_vortex, int overwrite, char* err_buf,
                    size_t err_buf_len);

#ifdef __cplusplus
}
#endif

#endif /* VEX_CAPI_H */