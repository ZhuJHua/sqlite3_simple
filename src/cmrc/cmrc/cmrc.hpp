// A minimal stand-in for CMakeRC (https://github.com/vector-of-bool/cmrc),
// covering only the surface that simple's pinyin.cc uses:
//
//   CMRC_DECLARE(pinyin_text);
//   auto fs = cmrc::pinyin_text::get_filesystem();
//   auto data = fs.open("contrib/pinyin.txt");
//   std::string(data.begin(), data.end())
//
// The real CMakeRC generates its resource table from CMake, which we do not
// run. The byte arrays are emitted by tool/generate_embedded.dart instead and
// registered through cmrc::detail::register_resource(). Keeping this header
// API-compatible means the vendored pinyin.cc needs no edits.

#ifndef SQLITE3_SIMPLE_CMRC_HPP
#define SQLITE3_SIMPLE_CMRC_HPP

#include <cstddef>
#include <cstring>
#include <stdexcept>
#include <system_error>
#include <string>
#include <vector>

namespace cmrc {

class file {
 public:
  using iterator = const char *;
  using const_iterator = iterator;

  file() = default;
  file(const char *begin, const char *end) : begin_(begin), end_(end) {}

  iterator begin() const { return begin_; }
  iterator end() const { return end_; }
  iterator cbegin() const { return begin_; }
  iterator cend() const { return end_; }
  std::size_t size() const { return static_cast<std::size_t>(end_ - begin_); }

 private:
  const char *begin_ = nullptr;
  const char *end_ = nullptr;
};

namespace detail {

struct entry {
  const char *ns;
  const char *path;
  const char *data;
  std::size_t size;
};

// Populated by static initializers in the generated resource translation
// unit. Function-local static keeps initialization order well defined.
inline std::vector<entry> &registry() {
  static std::vector<entry> r;
  return r;
}

inline bool register_resource(const char *ns, const char *path, const char *data, std::size_t size) {
  registry().push_back(entry{ns, path, data, size});
  return true;
}

inline file open_in(const char *ns, const std::string &path) {
  for (const entry &e : registry()) {
    if (std::strcmp(e.ns, ns) == 0 && path == e.path) {
      return file(e.data, e.data + e.size);
    }
  }
  throw std::system_error(std::make_error_code(std::errc::no_such_file_or_directory),
                          "no such embedded resource: " + path);
}

class embedded_filesystem {
 public:
  explicit embedded_filesystem(const char *ns) : ns_(ns) {}

  file open(const std::string &path) const { return open_in(ns_, path); }

  bool exists(const std::string &path) const {
    for (const entry &e : registry()) {
      if (std::strcmp(e.ns, ns_) == 0 && path == e.path) return true;
    }
    return false;
  }

 private:
  const char *ns_;
};

}  // namespace detail

using detail::embedded_filesystem;

}  // namespace cmrc

// Declares cmrc::<ns>::get_filesystem(). The real CMakeRC also emits an
// extern symbol to force the resource object file to be linked in; our
// resources live in a translation unit that is always part of the library, so
// the declaration alone is enough.
#define CMRC_DECLARE(ns)                                                  \
  namespace cmrc {                                                        \
  namespace ns {                                                          \
  inline ::cmrc::embedded_filesystem get_filesystem() {                   \
    return ::cmrc::embedded_filesystem(#ns);                              \
  }                                                                       \
  }                                                                       \
  }                                                                       \
  static_assert(true, "")

#endif  // SQLITE3_SIMPLE_CMRC_HPP
