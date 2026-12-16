# Right half (BLE split peripheral) only; the source is also guarded on the
# kscan_charging devicetree node from toucan_right.overlay.
if(CONFIG_ZMK_SPLIT_BLE AND NOT CONFIG_ZMK_SPLIT_ROLE_CENTRAL)
  # Shield sources build into the zephyr library, which lacks ZMK's headers;
  # CMAKE_SOURCE_DIR is zmk/app (same approach as nice_view_gem/CMakeLists.txt).
  zephyr_library_include_directories(${CMAKE_SOURCE_DIR}/include)
  zephyr_library_sources(charging_resend.c)
endif()
