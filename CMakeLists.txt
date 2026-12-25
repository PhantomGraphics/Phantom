cmake_minimum_required(VERSION 3.20)

set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>DLL")

project(Phantom LANGUAGES CXX)

# Ninja parses /showIncludes to track header dependencies. CMake's cached
# compiler probe can contain a prefix decoded using a different code page.
# Probe the actual output bytes again instead of linking stale objects with
# incompatible class layouts when the invoking shell changes.
if(MSVC AND CMAKE_GENERATOR MATCHES "Ninja")
    set(_phantom_showincludes_dir "${CMAKE_BINARY_DIR}/CMakeFiles/PhantomShowIncludes")
    file(MAKE_DIRECTORY "${_phantom_showincludes_dir}")
    file(WRITE "${_phantom_showincludes_dir}/probe.h" "\n")
    file(WRITE "${_phantom_showincludes_dir}/probe.cpp" "#include \"probe.h\"\n")
    execute_process(
        COMMAND "${CMAKE_CXX_COMPILER}" /nologo /utf-8 /showIncludes /c probe.cpp
        WORKING_DIRECTORY "${_phantom_showincludes_dir}"
        OUTPUT_VARIABLE _phantom_showincludes_output
        ERROR_VARIABLE _phantom_showincludes_error
        RESULT_VARIABLE _phantom_showincludes_result
        ENCODING NONE)
    if(_phantom_showincludes_result EQUAL 0 AND
       _phantom_showincludes_output MATCHES "(^|\n)([^\n]+: +)[A-Za-z]:[^\n]*probe.h")
        set(CMAKE_CL_SHOWINCLUDES_PREFIX "${CMAKE_MATCH_2}")
    else()
        message(FATAL_ERROR "Could not detect MSVC /showIncludes prefix: ${_phantom_showincludes_error}")
    endif()
endif()

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    # This is normally supplied by CMakePresets.json (windows-debug / windows-release
    # etc.). If it is missing here it usually means a preset re-configure lost it
    # -- e.g. a bare compiler name in a preset's cacheVariables making CMake wipe
    # the cache and re-run configure (that bug silently turned Release builds into
    # Debug-CRT ones until 2026-09-04). Warn loudly rather than let it pass unseen.
    message(WARNING "CMAKE_BUILD_TYPE was not set -- defaulting to Debug. "
                    "If you meant to build Release, re-run with a preset "
                    "(cmake --preset windows-release) or -DCMAKE_BUILD_TYPE=Release.")
    set(CMAKE_BUILD_TYPE Debug CACHE STRING "Build type" FORCE)
endif()

enable_testing()

# Public components pinned by this superproject as Git submodules.
#
# CGLib became a self-contained CMake build (its top-level CMakeLists.txt now
# add_subdirectory()s every one of its own modules -- Numerics/File/
# Volume/Terrain/Space/Renderer/GltfRenderer/Animation/Editor/Effects
# -- and registers their tests). So this list only names CGLib once
# plus the projects that sit on top of it; listing CGLib's sub-modules here as
# well would add the same source directories a second time ("binary directory
# is already used to build a source directory").
#
# CGLib defaults its test suites off when it is add_subdirectory()'d rather than
# top-level; the superproject wants them, so default the options to ON before pulling
# CGLib in. An explicit -D...=OFF still wins. The shared phantom_add_*_core() builders are idempotent, so the
# Physics/RayTracer/PointCloud entries reuse whatever CGLib already built.
option(CGLIB_BUILD_TESTING "Build CGLib's GoogleTest suites" ON)
option(CGLIB_BUILD_VIEWERS "Build CGLib's viewer executables (the scenario runners need them)" ON)

# Repo-root-relative includes ("CGLib/Math/Core/Vector3d.h", "Physics/Core/
# RigidBody.h") are the convention across every module here. Each module's own
# CMakeLists.txt puts its REPO_ROOT (= this directory) on the include path of
# the targets it owns, but the shared Vulkan-app core libs (VkAppBaseCore,
# VkRendererCore, ...) are built by whichever module is configured first --
# CGLib, whose standalone build resolves "CGLib/..." through a generated
# forwarding-header tree rather than this real parent directory. Anchoring the
# include path here, before any add_subdirectory(), makes both prefixes resolve
# for every target regardless of who builds the shared core first.
include_directories(${CMAKE_CURRENT_SOURCE_DIR})

include(${CMAKE_CURRENT_SOURCE_DIR}/cmake/PhantomIdeLayout.cmake)
phantom_ide_source_groups()

# CGLib's *Core.lib static libraries are consumed by the private CGApp msbuild layer
# (CGApp/build_cgapp.ps1 -> Phantom2026.sln). Those .vcxproj files resolve every CGLib core
# lib from build/<preset>/CGLib/. CGLib's own build instead drops each in the subdirectory of
# whichever module first defines the shared target -- an internal ordering detail that shifts
# as modules are added (e.g. VkAppBaseCore moved from CGLib/Volume/ to CGLib/Animation/ once
# the superproject started building every CGLib module). Pin them all to build/<preset>/CGLib/
# so the CGApp .vcxproj library paths stay correct. Scoped to CGLib only -- Physics/RayTracer/
# PointCloud keep their own per-module output dirs (CGApp .vcxproj files reference those too).
set(_phantom_saved_archive_dir "${CMAKE_ARCHIVE_OUTPUT_DIRECTORY}")
set(CMAKE_ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/CGLib")
add_subdirectory(CGLib)
set(CMAKE_ARCHIVE_OUTPUT_DIRECTORY "${_phantom_saved_archive_dir}")

set(PHANTOM_PUBLIC_MODULES
    Physics
    RayTracer
    PointCloud)

foreach(module IN LISTS PHANTOM_PUBLIC_MODULES)
    if(NOT EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/${module}/CMakeLists.txt")
        message(FATAL_ERROR
            "Required submodule '${module}' is unavailable. Clone with "
            "--recurse-submodules, or run: git submodule update --init --recursive")
    endif()

    add_subdirectory(${module})
endforeach()

# Optional downstream native projects reuse this build's Core and GoogleTest targets.
# Public Phantom builds stay independent of private consumers such as CGApp.
set(PHANTOM_EXTRA_PROJECTS "" CACHE STRING "Additional native CMake source directories")
foreach(extra_project IN LISTS PHANTOM_EXTRA_PROJECTS)
    get_filename_component(extra_project "${extra_project}" ABSOLUTE)
    get_filename_component(extra_name "${extra_project}" NAME)
    add_subdirectory("${extra_project}" "extensions/${extra_name}")
endforeach()

phantom_ide_layout()
