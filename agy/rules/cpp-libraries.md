---
trigger: always_on
description: "C++ libraries and container conventions for eyalamirmusic/eacp, eyalamirmusic/Miro, and ea_data_structures."
---

# C++ libraries and containers (`eacp` / `Miro` / `ea_data_structures`)

In C++ codebases built on `eyalamirmusic/eacp`, `eyalamirmusic/Miro`, and `ea_data_structures`:

- Prefer `EA::Vector<T>` (`<ea_data_structures/Structures/Vector.h>`, CMake target `ea_data_structures`) and `EA::OwningPointer<T>` (`<ea_data_structures/Pointers/OwningPointer.h>`) over `std::vector<T>` and `std::unique_ptr<T>` in structs, headers, implementations, and unit tests. Use `std::vector` only at the exact call boundary of a third-party C++ API that requires it.
- Use `Miro::JSON` and `MIRO_REFLECT_MEMBERS` (`eyalamirmusic/Miro`) for JSON parsing, serialization, and schema reflection — never `nlohmann::json`, `common_json`, or ad-hoc JSON helpers.
- Reuse existing stack primitives (`eacp::HTTP::Server`, `eacp::Strings`, `eacp::Base64`, `chowdsp_fft` instead of `PocketFft`), and extract shared native functionality into small atomic `lib/<project>_<module>` libraries with fast unit tests.
