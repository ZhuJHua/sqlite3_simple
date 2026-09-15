// Headers that the vendored Simple sources use but do not include.
//
// This is force-included before every translation unit (`-include` / `/FI`) so
// that `src/simple/` can stay byte-identical to upstream: patching the vendored
// tree would mean every future sync stops being a plain overwrite.
//
// - <iterator>: simple_tokenizer.cc uses std::back_inserter at lines 85 and
//   183 without including it. libstdc++ and libc++ happen to pull <iterator>
//   in through other headers, and with USE_JIEBA the cppjieba headers do it
//   too — so this only surfaces on MSVC with jieba disabled. Reported
//   upstream-worthy, but force-including is cheaper than carrying a patch.

#ifndef SQLITE3_SIMPLE_MISSING_INCLUDES_H
#define SQLITE3_SIMPLE_MISSING_INCLUDES_H

#include <iterator>

#endif  // SQLITE3_SIMPLE_MISSING_INCLUDES_H
