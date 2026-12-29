#!/usr/bin/env bash
set -euo pipefail
unset DISPLAY WAYLAND_DISPLAY
/usr/lib/xgc/xrpc/python/bin/python3 -c "import sys; assert sys.version_info >= (3,8); from xgc_xrpc.http import Client"

ROS_DISTRO="${ROS_DISTRO:-noetic}"
set +u
source "/opt/ros/${ROS_DISTRO}/setup.bash"
set -u

geometry_version="$(dpkg-query -W -f='${Version}' "ros-${ROS_DISTRO}-xgc-geometry-msgs")"
dpkg --compare-versions "${geometry_version}" ge '2.0.0-4'
dpkg --compare-versions "$(dpkg-query -W -f='${Version}' libxgc-chassis-hold2)" ge 0.2.0-6~focal
dpkg --compare-versions "$(dpkg-query -W -f='${Version}' libxgc-xrpc3)" ge 0.2.1-9~focal

version="$(awk '/^version:/ {print $2; exit}' "$(dirname "$0")/../product.yml")"
for package in gazebo-sim-worlds gazebo-scene simple-lidar gazebo-rendering; do
  test "$(dpkg-query -W -f='${Status} ${Version}' "ros-${ROS_DISTRO}-xgc-$package")" = "install ok installed $version"
done
for definition in gazebo-client gazebo-server gazebo-server-hybrid; do
  test -s "/usr/share/xgc2/process-definitions/${definition}.json"
done
test "$(rospack find gazebo_sim_worlds)" = "/opt/ros/${ROS_DISTRO}/share/gazebo_sim_worlds"
test "$(rospack find xgc2_gazebo_scene)" = "/opt/ros/${ROS_DISTRO}/share/xgc2_gazebo_scene"
test "$(rospack find xgc2_simple_lidar)" = "/opt/ros/${ROS_DISTRO}/share/xgc2_simple_lidar"
test "$(rospack find xgc2_gazebo_rendering)" = "/opt/ros/${ROS_DISTRO}/share/xgc2_gazebo_rendering"

# Install consumers must opt in to each scene library. A blanket plugin
# export can pull a simulation world into an unrelated camera or ROS node.
scene_share="/opt/ros/${ROS_DISTRO}/share/xgc2_gazebo_scene"
test -s "$scene_share/cmake/XgcSceneTargets.cmake"
if grep -Eq '^Libs:.*-l(obstaclePathPlugin|xgc2_(gazebo_scene|simulation_|scene_model))' \
    "/opt/ros/${ROS_DISTRO}/lib/pkgconfig/xgc2_gazebo_scene.pc"; then
  echo 'The scene pkg-config file exports implementation libraries.' >&2
  exit 1
fi
for plugin in xgc2_simple_lidar xgc2_simple_lidar_cpu; do
  scene_libs=$(readelf -d "/opt/ros/${ROS_DISTRO}/lib/lib$plugin.so" |
    sed -nE 's/.*NEEDED.*\[(lib(xgc2_(gazebo_scene|simulation_|scene_model)|obstaclePathPlugin)[^]]*\.so)\].*/\1/p')
  if [[ "$scene_libs" != libxgc2_simulation_ros_master.so ]]; then
    echo "$plugin directly loads unexpected scene libraries: $scene_libs" >&2
    exit 1
  fi
done

world_root="/opt/ros/${ROS_DISTRO}/share/gazebo_sim_worlds"
test -f "${world_root}/worlds/empty/empty.world"
test -f "${world_root}/worlds/clearpath_playpen/clearpath_playpen.world"
test -f "${world_root}/worlds/corridor_dynamic_9/corridor_dynamic_9.world"
python3 - "${world_root}/worlds" <<'CATALOG'
from pathlib import Path
import sys

worlds = Path(sys.argv[1])
catalog = worlds / "catalog"
expected = {}
for folder in worlds.iterdir():
    if not folder.is_dir() or folder == catalog:
        continue
    for ext, filename in (("world", folder.name + ".world"), ("md", "README.md"), ("png", "preview.png")):
        source = folder / filename
        if ext != "png" or source.exists():
            expected[folder.name + "." + ext] = source
if not expected or set(expected) != {item.name for item in catalog.iterdir()}:
    raise SystemExit("Installed catalog entries differ from the scene directories")
for name, source in expected.items():
    link = catalog / name
    if not source.is_file() or not link.is_symlink() or link.resolve() != source:
        raise SystemExit("Incorrect installed link " + name)
print("Verified", len(expected), "installed catalog links")
CATALOG
test -f "${world_root}/worlds/catalog/empty.world"
test -f "${world_root}/worlds/catalog/scene_editable.world"
test -f "${world_root}/models/corridor/model.sdf"
test -f "${world_root}/models/person/model.sdf"
test -f "${world_root}/models/jersey_barrier/model.sdf"
xmllint --noout "${world_root}/package.xml"

for library in \
    libxgc2_simple_lidar.so \
    libxgc2_simple_lidar_cpu.so \
    libxgc2_gazebo_rendering.so \
    libobstaclePathPlugin.so \
    libxgc2_gazebo_scene_contact.so \
    libxgc2_gazebo_scene_geometry.so \
    libxgc2_gazebo_scene_motion.so \
    libxgc2_scene_model.so \
    libxgc2_simulation_service.so \
    libxgc2_simulation_world.so \
    libxgc2_simulation_entity_ack.so \
    libxgc2_simulation_sensor_ack.so \
    libxgc2_simulation_ros_data.so \
    libxgc2_simulation_ros_master.so \
    libxgc2_gazebo_scene_system.so; do
  path="/opt/ros/${ROS_DISTRO}/lib/${library}"
  test -f "$path"
  dependencies="$(ldd "$path")"
  if [[ "$dependencies" == *"not found"* ]]; then
    echo "Unresolved shared libraries for $path" >&2
    echo "$dependencies" >&2
    exit 1
  fi
done
for header in scene_model obstacle_path_plugin native_world_extension native_component_binding world_startup_binding; do
  test -s "/opt/ros/${ROS_DISTRO}/include/xgc2_gazebo_scene/$header.hpp"
done
test ! -e "/opt/ros/${ROS_DISTRO}/share/xgc2_gazebo_scene/srv/ConfigureMotions.srv"
test ! -e "/opt/ros/${ROS_DISTRO}/share/xgc2_gazebo_scene/srv/StopMotions.srv"
test ! -e "/opt/ros/${ROS_DISTRO}/lib/libxgc2_scene_authoring_world.so"
test -x "/opt/ros/${ROS_DISTRO}/lib/xgc2_gazebo_scene/spawn_robot_model"
env -i PATH=/usr/bin:/bin "/opt/ros/${ROS_DISTRO}/lib/xgc2_gazebo_scene/spawn_robot_model" --help >/dev/null
test -f "/opt/ros/${ROS_DISTRO}/lib/python3/dist-packages/xgc2_gazebo_scene/placement.py"
test -x "/opt/ros/${ROS_DISTRO}/lib/xgc2_simple_lidar/launch_robot.py"
test -f "/opt/ros/${ROS_DISTRO}/lib/python3/dist-packages/xgc2_simple_lidar/configuration.py"
test -x "/opt/ros/${ROS_DISTRO}/lib/gazebo_sim_worlds/native_world_start"
test -f "${world_root}/launch/native_world.launch"
test -f "/opt/ros/${ROS_DISTRO}/share/xgc2_simple_lidar/package.xml"
test -f "/opt/ros/${ROS_DISTRO}/share/xgc2_simple_lidar/models/sensor.xacro"
test -f "/opt/ros/${ROS_DISTRO}/share/xgc2_simple_lidar/models/sensor.sdf.xacro"
test -f "/opt/ros/${ROS_DISTRO}/share/xgc2_simple_lidar/cmake/xgc2_simple_lidarConfig.cmake"
test -f "/opt/ros/${ROS_DISTRO}/include/xgc2_simple_lidar/scan_projection.hpp"
test -f "/opt/ros/${ROS_DISTRO}/lib/pkgconfig/xgc2_simple_lidar.pc"
test -f "/opt/ros/${ROS_DISTRO}/lib/libxgc2_simple_lidar.so"
test -f "/opt/ros/${ROS_DISTRO}/lib/libxgc2_simple_lidar_cpu.so"
test -f "/opt/ros/${ROS_DISTRO}/lib/libxgc2_gazebo_rendering.so"
test -f "/opt/ros/${ROS_DISTRO}/share/xgc2_gazebo_rendering/package.xml"
xmllint --noout "/opt/ros/${ROS_DISTRO}/share/xgc2_simple_lidar/package.xml"

for library in libobstaclePathPlugin.so libxgc2_gazebo_scene_system.so libxgc2_simulation_world.so libxgc2_simulation_entity_ack.so libxgc2_simulation_sensor_ack.so libxgc2_simulation_ros_data.so libxgc2_simple_lidar.so libxgc2_simple_lidar_cpu.so libxgc2_gazebo_rendering.so; do
  nm -D --defined-only "/opt/ros/${ROS_DISTRO}/lib/${library}" \
    | grep -E '[[:space:]]RegisterPlugin$' >/dev/null
done
if readelf -d \
    "/opt/ros/${ROS_DISTRO}/lib/libobstaclePathPlugin.so" \
    "/opt/ros/${ROS_DISTRO}/lib/libxgc2_gazebo_scene_motion.so" \
    "/opt/ros/${ROS_DISTRO}/lib/libxgc2_gazebo_scene_system.so" \
    "/opt/ros/${ROS_DISTRO}/lib/libxgc2_scene_model.so" \
    "/opt/ros/${ROS_DISTRO}/lib/libxgc2_simulation_service.so" \
    "/opt/ros/${ROS_DISTRO}/lib/libxgc2_simulation_world.so" \
    "/opt/ros/${ROS_DISTRO}/lib/libxgc2_simulation_entity_ack.so" \
    "/opt/ros/${ROS_DISTRO}/lib/libxgc2_simulation_sensor_ack.so" \
    "/opt/ros/${ROS_DISTRO}/lib/libxgc2_simulation_ros_data.so" \
    "/opt/ros/${ROS_DISTRO}/lib/libxgc2_simulation_ros_master.so" \
    | grep -Eq '(RPATH|RUNPATH)'; then
  echo "Installed Gazebo Scene libraries contain RPATH/RUNPATH" >&2
  exit 1
fi
if readelf -d "/opt/ros/${ROS_DISTRO}/lib/libxgc2_simple_lidar.so" "/opt/ros/${ROS_DISTRO}/lib/libxgc2_simple_lidar_cpu.so" | grep -Eq '(RPATH|RUNPATH)'; then
  echo "Installed simple lidar library contains RPATH/RUNPATH" >&2
  exit 1
fi
# The lidar plugins link the scene package's shared ROS master watcher.
dpkg-query -W -f '${Depends}\n' "ros-${ROS_DISTRO}-xgc-simple-lidar" \
  | grep -Eq "(^|, )ros-${ROS_DISTRO}-xgc-gazebo-scene \(= "

/usr/lib/xgc/xrpc/python/bin/python3 -c 'from xgc2_geometry_msgs.msg import SceneSnapshot, SceneState; from xgc2_gazebo_scene.simulation_client import SimulationClient'
/usr/lib/xgc/xrpc/python/bin/python3 -c 'from xgc2_gazebo_scene.placement import discover_world, place_entity; from xgc2_simple_lidar.configuration import robot_parameters, surface_parameters'

for pkg in \
    "ros-${ROS_DISTRO}-xgc-gazebo-rendering" \
    "ros-${ROS_DISTRO}-xgc-simple-lidar" \
    "ros-${ROS_DISTRO}-xgc-gazebo-scene" \
    "ros-${ROS_DISTRO}-xgc-gazebo-sim-worlds"; do
  cp_file="/usr/share/doc/${pkg}/copyright"
  test -s "${cp_file}"
  if grep -Eiq 'PENDING|\bTODO\b|LicenseRef-XGC-NonCommercial-1\.0' "${cp_file}"; then echo "Unexpected notice in $cp_file" >&2; exit 1; fi
  case "${pkg}" in
    "ros-${ROS_DISTRO}-xgc-gazebo-rendering")
      grep -Fq 'MIT License' "${cp_file}"
      ;;
    "ros-${ROS_DISTRO}-xgc-simple-lidar")
      grep -Fq 'BSD 3-Clause License' "${cp_file}"
      ;;
    "ros-${ROS_DISTRO}-xgc-gazebo-scene")
      grep -Fq 'BSD 3-Clause License' "${cp_file}"
      grep -Fq 'Zhefan Xu' "${cp_file}"
      grep -Fq 'MIT License' "${cp_file}"
      ;;
    "ros-${ROS_DISTRO}-xgc-gazebo-sim-worlds")
      grep -Fq 'BSD 3-Clause License' "${cp_file}"
      grep -Fq 'Clearpath Robotics' "${cp_file}"
      grep -Fq 'Zhefan Xu' "${cp_file}"
      grep -Fq 'Nathan Koenig' "${cp_file}"
      grep -Fq 'Creative Commons Attribution 3.0' "${cp_file}"
      grep -Fq 'Marina Kollmitz' "${cp_file}"
      grep -Fq 'Aurelien Roy' "${cp_file}"
      grep -Fq 'PX4 Development Team' "${cp_file}"
      grep -Fq 'Autonomous Systems Lab' "${cp_file}"
      ;;
  esac
done

echo "Installed scene packages check passed"
