# The scene package owns the link names. This file is loaded by catkin
# for both in-tree builds and installed consumers.
function(_xgc_scene_target public_name library)
  if(TARGET XgcScene::${public_name})
    return()
  endif()
  if(TARGET ${library})
    add_library(XgcScene::${public_name} ALIAS ${library})
    return()
  endif()
  set(path "${xgc2_gazebo_scene_PREFIX}/lib/lib${library}.so")
  if(NOT EXISTS "${path}")
    message(FATAL_ERROR "Incomplete xgc2_gazebo_scene installation: missing ${path}")
  endif()
  add_library(XgcScene::${public_name} SHARED IMPORTED GLOBAL)
  set_target_properties(XgcScene::${public_name} PROPERTIES
    IMPORTED_LOCATION "${path}"
    INTERFACE_INCLUDE_DIRECTORIES "${xgc2_gazebo_scene_INCLUDE_DIRS}")
endfunction()

_xgc_scene_target(RosMaster xgc2_simulation_ros_master)
_xgc_scene_target(SimulationService xgc2_simulation_service)
