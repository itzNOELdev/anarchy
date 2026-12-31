// match <icons.match> <size> <out dir> <128px RGBA file>...: what collar draws
// on a titlebar for each icon, as raw RGBA.
#include "iconMatch.hpp"

#include <filesystem>
#include <fstream>
#include <iterator>

int main(int argc, char** argv) {
  const auto wanted = IconMatch::readWanted(argv[1]);
  if (!wanted)
    return 1;
  for (int i = 4; i < argc; i++) {
    std::ifstream     file(argv[i], std::ios::binary);
    IconMatch::SImage icon{IconMatch::SOURCE_SIZE, {std::istreambuf_iterator<char>(file), {}}};
    const auto        drawn = IconMatch::match(icon, wanted->theme, std::stoi(argv[2]));
    if (drawn.rgba.empty())
      return 1;
    std::ofstream(std::string(argv[3]) + "/collar-" + std::filesystem::path(argv[i]).stem().string() + ".rgba", std::ios::binary)
        .write(reinterpret_cast<const char*>(drawn.rgba.data()), drawn.rgba.size());
  }
}
