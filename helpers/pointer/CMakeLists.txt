# No dependencies beyond the kernel headers.
add_executable(corium-pointer src/main.cpp)
target_compile_options(corium-pointer PRIVATE -Wall -Wextra)
