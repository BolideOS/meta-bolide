cmake_minimum_required(VERSION 3.16)
project(bolide-dictation C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
if(NOT CMAKE_BUILD_TYPE)
    set(CMAKE_BUILD_TYPE Release)
endif()

include(GNUInstallDirs)

set(TRANSCRIBE_DIR "${CMAKE_CURRENT_SOURCE_DIR}/transcribe.cpp" CACHE PATH
    "transcribe.cpp with the patches of this package")
set(DICTATION_MODEL "${CMAKE_INSTALL_FULL_DATADIR}/bolide-dictation/model.gguf" CACHE STRING
    "Speech model")
set(DICTATION_SOURCE "source.droid" CACHE STRING "PulseAudio source")

option(DICTATION_ONLY_TESTS "Only the parts that need neither Qt D-Bus nor the engine" OFF)

enable_testing()
add_executable(test-endpointer EXCLUDE_FROM_ALL tests/test_endpointer.cpp src/endpointer.cpp)
target_include_directories(test-endpointer PRIVATE src)
add_test(NAME endpointer COMMAND test-endpointer)
if(DICTATION_ONLY_TESTS)
    return()
endif()

find_package(Qt5 REQUIRED COMPONENTS Core DBus)
find_package(PkgConfig REQUIRED)
pkg_check_modules(PULSE REQUIRED IMPORTED_TARGET libpulse-simple)

set(TRANSCRIBE_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(TRANSCRIBE_BUILD_EXAMPLES OFF CACHE BOOL "" FORCE)
set(TRANSCRIBE_INSTALL OFF CACHE BOOL "" FORCE)
add_subdirectory("${TRANSCRIBE_DIR}" transcribe EXCLUDE_FROM_ALL)
# It looks for its own headers in the top directory of the whole build.
target_include_directories(transcribe PUBLIC "${TRANSCRIBE_DIR}/include")

add_executable(bolide-dictation-service
    src/main.cpp
    src/dictation.cpp
    src/endpointer.cpp
    src/recogniser.cpp
    src/recorder.cpp)
target_compile_options(bolide-dictation-service PRIVATE -Wall -Wextra)
target_compile_definitions(bolide-dictation-service PRIVATE
    DICTATION_MODEL="${DICTATION_MODEL}"
    DICTATION_SOURCE="${DICTATION_SOURCE}")
target_link_libraries(bolide-dictation-service PRIVATE
    Qt5::Core Qt5::DBus PkgConfig::PULSE transcribe)

install(TARGETS bolide-dictation-service DESTINATION ${CMAKE_INSTALL_BINDIR})
install(FILES data/bolide-dictation.service DESTINATION lib/systemd/user)
install(FILES data/org.bolideos.Dictation.service
    DESTINATION ${CMAKE_INSTALL_DATADIR}/dbus-1/services)
install(FILES qml/Dictation.qml DESTINATION ${CMAKE_INSTALL_LIBDIR}/qml/org/bolide/dictation)
