cmake_minimum_required(VERSION 3.14)
project(video_frames_library VERSION 0.1.0 LANGUAGES CXX)

add_library(video_frames SHARED "video_frames.cpp")
set_target_properties(video_frames PROPERTIES OUTPUT_NAME "video_frames" CXX_STANDARD 17 CXX_STANDARD_REQUIRED ON)
target_compile_definitions(video_frames PRIVATE UNICODE _UNICODE NOMINMAX)
target_link_libraries(video_frames PRIVATE mfplat mfreadwrite mfuuid ole32 propsys)

set(video_frames_bundled_libraries $<TARGET_FILE:video_frames> PARENT_SCOPE)
