cmake_minimum_required(VERSION 3.22)
project(vex_bridge LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

find_package(Quixote CONFIG REQUIRED COMPONENTS arrow_adapter vortex)
find_package(Arrow CONFIG REQUIRED)

add_library(vex_bridge SHARED vex_convert.cc)
target_include_directories(vex_bridge PUBLIC "${CMAKE_CURRENT_SOURCE_DIR}")
target_link_libraries(vex_bridge PRIVATE Quixote::vortex Quixote::arrow Arrow::arrow_shared)

if(APPLE)
  set_target_properties(vex_bridge PROPERTIES INSTALL_NAME_DIR "@loader_path")
elseif(UNIX)
  set_target_properties(vex_bridge PROPERTIES BUILD_RPATH "\$ORIGIN")
endif()

if(DEFINED VEX_BRIDGE_RPATH)
  set_target_properties(vex_bridge PROPERTIES
    INSTALL_RPATH "${VEX_BRIDGE_RPATH}"
    BUILD_WITH_INSTALL_RPATH TRUE)
endif()