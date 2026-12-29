#!/usr/bin/env bash
set -euo pipefail

INSTALL_ROOT=""
OUTPUT_DIR=""
ROS_DISTRO="${ROS_DISTRO:-noetic}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

product_version() {
  awk -F': *' '/^version:[[:space:]]*/ {print $2; exit}' "${REPO_ROOT}/.xgc2/product.yml"
}

VERSION="${PACKAGE_VERSION:-$(product_version)}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --install-root)
      INSTALL_ROOT="$2"
      shift 2
      ;;
    --output-dir)
      OUTPUT_DIR="$2"
      shift 2
      ;;
    *)
      echo "unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

if [[ -z "${INSTALL_ROOT}" || -z "${OUTPUT_DIR}" ]]; then
  echo "--install-root and --output-dir are required" >&2
  exit 1
fi

ARCH="$(dpkg --print-architecture)"
PREFIX="/opt/ros/${ROS_DISTRO}"
PREFIX_ROOT="${INSTALL_ROOT}${PREFIX}"
BUILD_DIR="$(mktemp -d)"

cleanup() {
  rm -rf "${BUILD_DIR}"
}
trap cleanup EXIT

mkdir -p "${OUTPUT_DIR}"
rm -f "${OUTPUT_DIR}"/*.deb

copy_path() {
  local src="$1"
  local dst_root="$2"
  if [[ -e "${src}" ]]; then
    mkdir -p "${dst_root}$(dirname "${src#${INSTALL_ROOT}}")"
    cp -a "${src}" "${dst_root}${src#${INSTALL_ROOT}}"
  fi
}

write_copyright() {
  local pkg_root="$1"
  local package="$2"
  local doc_dir="${pkg_root}/usr/share/doc/${package}"
  local bsd3_lic="${REPO_ROOT}/LICENSES/BSD-3-Clause.txt"
  local mit_lic="${REPO_ROOT}/LICENSES/MIT.txt"
  local zhefan_lic="${REPO_ROOT}/LICENSES/Zhefan-Xu-uav_simulator-LICENSE.txt"
  local osrf_lic="${REPO_ROOT}/LICENSES/osrf-gazebo_models-LICENSE.txt"
  local kalibr_lic="${REPO_ROOT}/LICENSES/ethz-asl-kalibr-LICENSE.txt"
  local clearpath_world="${REPO_ROOT}/gazebo_sim_worlds/worlds/clearpath_playpen/clearpath_playpen.world"
  local big_box_lic="${REPO_ROOT}/LICENSES/PX4-BSD.txt"

  mkdir -p "${doc_dir}"
  case "${package}" in
    "ros-${ROS_DISTRO}-xgc-gazebo-rendering")
      test -s "${mit_lic}" || { echo "missing required license file: ${mit_lic}" >&2; exit 1; }
      {
        printf 'Upstream-Name: xgc2_gazebo_rendering\n'
        printf 'Source: https://github.com/XGroundControl/xgc-gazebo-classic-scenes\n\n'
        printf 'Files: *\n'
        printf 'Copyright: 2026 XGC Team\n'
        printf 'License: MIT\n\n'
        tr -d '\r' < "${mit_lic}"
      } > "${doc_dir}/copyright"
      ;;
    "ros-${ROS_DISTRO}-xgc-simple-lidar")
      test -s "${bsd3_lic}" || { echo "missing required license file: ${bsd3_lic}" >&2; exit 1; }
      {
        printf 'Upstream-Name: xgc2_simple_lidar\n'
        printf 'Source: https://github.com/XGroundControl/xgc-gazebo-classic-scenes\n\n'
        printf 'Files: *\n'
        printf 'Copyright: 2026, XGC2 contributors\n'
        printf 'License: BSD-3-Clause\n\n'
        tr -d '\r' < "${bsd3_lic}"
      } > "${doc_dir}/copyright"
      ;;
    "ros-${ROS_DISTRO}-xgc-gazebo-scene")
      test -s "${bsd3_lic}" || { echo "missing required license file: ${bsd3_lic}" >&2; exit 1; }
      test -s "${zhefan_lic}" || { echo "missing required license file: ${zhefan_lic}" >&2; exit 1; }
      {
        printf 'Upstream-Name: xgc2_gazebo_scene\n'
        printf 'Source: https://github.com/XGroundControl/xgc-gazebo-classic-scenes\n\n'
        printf 'Files: *\n'
        printf 'Copyright: 2026, XGC2 contributors\n'
        printf 'License: BSD-3-Clause\n\n'
        tr -d '\r' < "${bsd3_lic}"
        printf '\nFiles: include/xgc2_gazebo_scene/obstacle_path_plugin.hpp src/obstacle_path_plugin.cpp\n'
        printf 'Source: https://github.com/Zhefan-Xu/CERLAB-UAV-Autonomy\n'
        printf '        https://github.com/Zhefan-Xu/uav_simulator\n'
        printf 'Copyright: 2023 Zhefan Xu\n'
        printf 'Comment: Modified by XGC2 contributors: renamed headers to xgc2_gazebo_scene/obstacle_path_plugin.hpp, added positive finite speed validation via xgc2_gazebo_scene::SegmentDuration, and adapted build integration for Gazebo Classic 11.\n'
        printf 'License: MIT\n\n'
        tr -d '\r' < "${zhefan_lic}"
      } > "${doc_dir}/copyright"
      ;;
    "ros-${ROS_DISTRO}-xgc-gazebo-sim-worlds")
      local req
      for req in "${bsd3_lic}" "${clearpath_world}" "${zhefan_lic}" "${osrf_lic}" "${kalibr_lic}" "${big_box_lic}"; do
        test -s "${req}" || { echo "missing required license or provenance input: ${req}" >&2; exit 1; }
      done
      {
        printf 'Upstream-Name: gazebo_sim_worlds\n'
        printf 'Source: https://github.com/XGroundControl/xgc-gazebo-classic-scenes\n\n'
        printf 'Files: *\n'
        printf 'Copyright: 2026, XGC2 contributors\n'
        printf 'License: BSD-3-Clause\n\n'
        tr -d '\r' < "${bsd3_lic}"
        printf '\nFiles: worlds/clearpath_playpen/clearpath_playpen.world worlds/catalog/clearpath_playpen.world\n'
        printf 'Copyright: 2015, Clearpath Robotics, Inc.\n'
        printf 'Comment: Packaged for XGC2 Gazebo Classic worlds with catalog index metadata.\n'
        printf 'License: BSD-3-Clause\n\n'
        sed -n '3,24p' "${clearpath_world}" | tr -d '\r'
        printf '\nFiles: models/bridge/* models/tunnel/* models/tunnel_c_shape/* models/tunnel_s_shape/* models/tunnel_straight/* models/tunnel_exp/* models/tunnel_wall/* models/building_2F/* models/building_4F/* models/floorplan1/* models/floorplan2/* models/floorplan3/* models/floorplan4/* models/corridor/* models/room_wall_14_14/* models/square/* models/small_box/* models/box_1_1_2/* models/box_1.8_1_2/* models/box3_2_3.5/* models/ob_triangle_2/* models/ob_wall_2/* models/obstacle_L_shape_2_2/* worlds/bridge_static/* worlds/building_*/* worlds/corridor_dynamic_9/* worlds/corridor_exp/* worlds/corridor_static/* worlds/drone_arena*/* worlds/floor*/* worlds/gen_env_*/* worlds/generated_env*/* worlds/room_*/* worlds/simple_box_*/* worlds/square_*/* worlds/test/* worlds/test2/* worlds/test_empty/* worlds/test_mill19_*/* worlds/tunnel_*/*\n'
        printf 'Source: https://github.com/Zhefan-Xu/CERLAB-UAV-Autonomy\n'
        printf '        https://github.com/Zhefan-Xu/uav_simulator\n'
        printf 'Copyright: 2023 Zhefan Xu\n'
        printf 'Comment: Adapted for XGC2 Gazebo Classic worlds with catalog metadata and offline model:// references.\n'
        printf 'License: MIT\n\n'
        tr -d '\r' < "${zhefan_lic}"
        printf '\nFiles: models/asphalt_plane/* models/construction_barrel/* models/construction_cone/* models/dumpster/* models/fire_hydrant/* models/jersey_barrier/*\n'
        printf 'Source: https://github.com/osrf/gazebo_models\n'
        printf 'Copyright: 2012 Nathan Koenig (and model authors Cole Biesemeyer, Nate Koenig, Thomas Koletschka)\n'
        printf 'Comment: Re-packaged from osrf/gazebo_models for offline Gazebo Classic simulation.\n'
        printf 'License: CC-BY-3.0\n\n'
        tr -d '\r' < "${osrf_lic}"
        printf '\nFiles: models/aprilgrid_6x6_tag36h11_88mm/source/aprilgrid_6x6_tag36h11_88mm_30pct.pdf models/aprilgrid_6x6_tag36h11_88mm/materials/textures/* models/aprilgrid_6x6_tag36h11_24mm_a4/materials/textures/*\n'
        printf 'Source: https://github.com/ethz-asl/kalibr\n'
        printf 'Copyright: 2014, Paul Furgale, Jérôme Maye and Jörn Rehder, Autonomous Systems Lab, ETH Zurich, Switzerland; 2014, Thomas Schneider, Skybotix AG, Switzerland\n'
        printf 'Comment: Calibration target PDF generated with Kalibr kalibr_create_target_pdf and rasterized to Gazebo Classic textures by XGC Team.\n'
        printf 'License: BSD-4-Clause\n\n'
        tr -d '\r' < "${kalibr_lic}"
        printf '\nFiles: models/big_box/* models/big_box3/*\n'
        printf 'Author: Aurelien Roy\n'
        printf 'Source: https://github.com/PX4/PX4-SITL_gazebo-classic/tree/9a5f62692222d009ee81aadb561b00f0b4e90886/models\n'
        printf 'License: BSD (mavlink_sitl_gazebo package.xml). PX4 terms follow.\n\n'
        tr -d '\r' < "${big_box_lic}"
        printf '\nFiles: models/person/*\n'
        printf 'Walking person by Marina Kollmitz, created with MakeHuman.\n'
        printf 'Source: https://github.com/osrf/gazebo_models/tree/8163eb4b5e7e21985c6591d1c0bfb56468c0093f/person_walking\n'
        printf 'The mesh and textures are unchanged. Model name and SDF settings adapted for these worlds.\n'
        printf 'License: CC-BY-3.0 as reproduced above. https://creativecommons.org/licenses/by/3.0/\n'
      } > "${doc_dir}/copyright"
      ;;
    *)
      echo "unknown scenes package for copyright: ${package}" >&2
      exit 2
      ;;
  esac
  chmod 0644 "${doc_dir}/copyright"
  test -s "${doc_dir}/copyright"
}

write_control() {
  local pkg_root="$1"
  local package="$2"
  local depends="$3"
  local description="$4"

  mkdir -p "${pkg_root}/DEBIAN" "${pkg_root}/usr/share/doc/${package}"
  {
    cat <<EOF
Package: ${package}
Version: ${VERSION}
Section: misc
Priority: optional
Architecture: ${ARCH}
Conflicts: ${package/-xgc-/-xgc2-}
Replaces: ${package/-xgc-/-xgc2-}
Maintainer: XGroundControl Maintainers <apt@xgroundcontrol.com>
EOF
    if [[ -n "${depends}" ]]; then
      printf 'Depends: %s\n' "${depends}"
    fi
    cat <<EOF
Description: ${description}
EOF
  } > "${pkg_root}/DEBIAN/control"
  printf '%s package\n' "${package}" > "${pkg_root}/usr/share/doc/${package}/README"
  write_copyright "${pkg_root}" "${package}"
  chmod 0755 "${pkg_root}/DEBIAN"
}

build_worlds_deb() {
  local package="ros-${ROS_DISTRO}-xgc-gazebo-sim-worlds"
  local pkg_root="${BUILD_DIR}/${package}"

  mkdir -p "${pkg_root}"
  copy_path "${PREFIX_ROOT}/share/gazebo_sim_worlds" "${pkg_root}"
  copy_path "${PREFIX_ROOT}/lib/gazebo_sim_worlds" "${pkg_root}"
  mkdir -p "${pkg_root}/usr/share/xgc2"
  mv "${pkg_root}${PREFIX}/share/gazebo_sim_worlds/process-definitions" "${pkg_root}/usr/share/xgc2/"
  for definition in gazebo-client gazebo-server gazebo-server-hybrid; do
    test -s "${pkg_root}/usr/share/xgc2/process-definitions/${definition}.json"
  done
  test -x "${pkg_root}${PREFIX}/lib/gazebo_sim_worlds/native_world_start"
  test -f "${pkg_root}${PREFIX}/share/gazebo_sim_worlds/launch/native_world.launch"
  test -f "${pkg_root}${PREFIX}/share/gazebo_sim_worlds/package.xml"
  test -f "${pkg_root}${PREFIX}/share/gazebo_sim_worlds/worlds/empty/empty.world"
  test -f "${pkg_root}${PREFIX}/share/gazebo_sim_worlds/worlds/catalog/scene_editable.world"
  test -f "${pkg_root}${PREFIX}/share/gazebo_sim_worlds/models/corridor/model.sdf"
  write_control \
    "${pkg_root}" \
    "${package}" \
    "ros-${ROS_DISTRO}-xgc-gazebo-scene (= ${VERSION}), python3-xgc-xrpc (>= 0.2.1-9~focal)" \
    "Reusable Gazebo Classic world and model assets for XGC2"
  fakeroot dpkg-deb --build \
    "${pkg_root}" \
    "${OUTPUT_DIR}/${package}_${VERSION}_${ARCH}.deb" >/dev/null
}

build_scene_deb() {
  local package="ros-${ROS_DISTRO}-xgc-gazebo-scene"
  local pkg_root="${BUILD_DIR}/${package}"
  local shlibdeps_output shlibdeps
  local shlibdeps_stderr="${BUILD_DIR}/scene-shlibdeps.stderr"
  local unexpected_stderr="${BUILD_DIR}/scene-shlibdeps-unexpected.stderr"
  local libraries=(
    libobstaclePathPlugin.so libxgc2_gazebo_scene_contact.so
    libxgc2_gazebo_scene_geometry.so libxgc2_gazebo_scene_motion.so
    libxgc2_gazebo_scene_system.so libxgc2_scene_model.so
    libxgc2_simulation_service.so libxgc2_simulation_world.so
    libxgc2_simulation_entity_ack.so libxgc2_simulation_sensor_ack.so
    libxgc2_simulation_ros_data.so libxgc2_simulation_ros_master.so
  )
  local plugins=(libobstaclePathPlugin.so libxgc2_gazebo_scene_system.so
    libxgc2_simulation_world.so libxgc2_simulation_entity_ack.so
    libxgc2_simulation_sensor_ack.so libxgc2_simulation_ros_data.so)
  local objects=() arguments=(-O "-x${package}" "-l${pkg_root}${PREFIX}/lib")
  mkdir -p "${pkg_root}"
  for directory in share/xgc2_gazebo_scene include/xgc2_gazebo_scene lib/xgc2_gazebo_scene \
      lib/python3/dist-packages/xgc2_gazebo_scene; do
    copy_path "${PREFIX_ROOT}/${directory}" "${pkg_root}"
  done
  find "${pkg_root}" -type d -name __pycache__ -prune -exec rm -rf {} +
  copy_path "${PREFIX_ROOT}/lib/pkgconfig/xgc2_gazebo_scene.pc" "${pkg_root}"
  for library in "${libraries[@]}"; do
    copy_path "${PREFIX_ROOT}/lib/${library}" "${pkg_root}"
    test -f "${pkg_root}${PREFIX}/lib/${library}"
    objects+=("${pkg_root}${PREFIX}/lib/${library}")
    arguments+=("-e${pkg_root}${PREFIX}/lib/${library}")
  done
  for file in share/xgc2_gazebo_scene/package.xml \
      lib/python3/dist-packages/xgc2_gazebo_scene/__init__.py \
      lib/python3/dist-packages/xgc2_gazebo_scene/simulation_client.py \
      lib/python3/dist-packages/xgc2_gazebo_scene/placement.py \
      include/xgc2_gazebo_scene/scene_model.hpp include/xgc2_gazebo_scene/simulation_service.hpp \
      include/xgc2_gazebo_scene/native_scene_controller.hpp; do
    test -f "${pkg_root}${PREFIX}/${file}"
  done
  for retired in share/xgc2_gazebo_scene/srv/ConfigureMotions.srv \
      share/xgc2_gazebo_scene/srv/StopMotions.srv lib/libxgc2_scene_authoring_world.so; do
    if [[ -e "${PREFIX_ROOT}/${retired}" ]]; then
      echo "Retired platform control remains in install root: ${retired}" >&2
      exit 1
    fi
  done
  test -x "${pkg_root}${PREFIX}/lib/xgc2_gazebo_scene/spawn_robot_model"
  mkdir -p "${BUILD_DIR}/debian"
  cat > "${BUILD_DIR}/debian/control" <<EOF
Source: xgc-gazebo-classic-scenes
Section: misc
Priority: optional
Maintainer: XGroundControl Maintainers <apt@xgroundcontrol.com>

Package: ${package}
Architecture: any
EOF
  # Analyze every real native DSO. Missing third-party or SDK package metadata
  # fails the build; no guessed dependency list substitutes for this evidence.
  shlibdeps_output="$(cd "${BUILD_DIR}"; dpkg-shlibdeps "${arguments[@]}" 2>"${shlibdeps_stderr}")"
  grep -Ev \
    "^dpkg-shlibdeps: warning: can't extract name and version from library name '(libxgc2_gazebo_scene_contact|libxgc2_gazebo_scene_geometry|libxgc2_gazebo_scene_motion|libxgc2_scene_model|libxgc2_simulation_service|libxgc2_simulation_ros_master|libroscpp|librosconsole|libroscpp_serialization|librostime|libcpp_common|librosconsole_backend_interface|librosconsole_log4cxx|libxmlrpcpp)\\.so'$|^dpkg-shlibdeps: warning: binaries to analyze should already be installed in their package's directory$" \
    "${shlibdeps_stderr}" >"${unexpected_stderr}" || true
  if [[ -s "${unexpected_stderr}" ]]; then
    cat "${unexpected_stderr}" >&2
    exit 1
  fi
  shlibdeps="${shlibdeps_output#shlibs:Depends=}"
  if [[ "${shlibdeps}" == "${shlibdeps_output}" || -z "${shlibdeps}" ]]; then
    echo "dpkg-shlibdeps did not produce native scene dependencies" >&2; exit 1
  fi
  for relation in 'libxgc-chassis-hold2 (>= 0.2.0-6~focal)' 'libxgc-xrpc3 (>= 0.2.1-9~focal)'; do
    if [[ ", $shlibdeps, " != *", $relation, "* ]]; then
      echo "Missing native scene dependency: $relation" >&2
      exit 1
    fi
  done
  if ! grep -Eq '(^|, )libgazebo11([[:space:]]|[(]|,|$)' <<<"$shlibdeps"; then
    echo "Missing native Gazebo dependency" >&2
    exit 1
  fi
  if grep -Eq '(^|, )(cmake|gazebo-dev|libgazebo11-dev|libeigen3-dev|libjsoncpp-dev|libxgc-xrpc-dev|libxgc-chassis-hold-dev|ros-noetic-message-generation)( |[(,]|$)' <<<"${shlibdeps}"; then
    echo "Native scene runtime dependencies leaked build-only packages" >&2; exit 1
  fi
  write_control "${pkg_root}" "${package}" \
    "${shlibdeps}, python3-xgc-xrpc (>= 0.2.1-9~focal), ros-noetic-gazebo-msgs, ros-noetic-geometry-msgs, ros-noetic-roscpp, ros-noetic-rospy, ros-noetic-rosgraph-msgs, ros-noetic-std-msgs, ros-noetic-xgc-geometry-msgs (>= 2.0.0-4)" \
    "Native Gazebo Classic simulation-v1 service and exact scene geometry with ROS user data"
  find "${pkg_root}" -type d -exec chmod 0755 {} +
  find "${pkg_root}" -type f -exec chmod 0644 {} +
  chmod 0755 "${pkg_root}${PREFIX}/lib/xgc2_gazebo_scene/spawn_robot_model"
  if readelf -d "${objects[@]}" | grep -Eq '(RPATH|RUNPATH)'; then
    echo "Native scene libraries contain build-time RPATH/RUNPATH" >&2; exit 1
  fi
  for plugin in "${plugins[@]}"; do
    if ! nm -D --defined-only "${pkg_root}${PREFIX}/lib/${plugin}" | grep -E '[[:space:]]RegisterPlugin$' >/dev/null; then
      echo "Gazebo plugin lacks RegisterPlugin: ${plugin}" >&2; exit 1
    fi
  done
  if LD_LIBRARY_PATH="${pkg_root}${PREFIX}/lib:${PREFIX}/lib${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}" \
      ldd "${objects[@]}" | grep -q 'not found'; then
    echo "Native scene libraries have unresolved dependencies" >&2; exit 1
  fi
  fakeroot dpkg-deb --build "${pkg_root}" "${OUTPUT_DIR}/${package}_${VERSION}_${ARCH}.deb" >/dev/null
}

build_lidar_deb() {
  local package="ros-${ROS_DISTRO}-xgc-simple-lidar"
  local pkg_root="${BUILD_DIR}/${package}"
  local scene_lib="${BUILD_DIR}/ros-${ROS_DISTRO}-xgc-gazebo-scene${PREFIX}/lib"
  local lidar_library="${pkg_root}${PREFIX}/lib/libxgc2_simple_lidar.so"
  local cpu_library="${pkg_root}${PREFIX}/lib/libxgc2_simple_lidar_cpu.so"
  local shlibdeps_output
  local shlibdeps
  local shlibdeps_stderr="${BUILD_DIR}/lidar-dpkg-shlibdeps.stderr"
  local unexpected_stderr="${BUILD_DIR}/lidar-dpkg-shlibdeps-unexpected.stderr"

  mkdir -p "${pkg_root}"
  copy_path "${PREFIX_ROOT}/share/xgc2_simple_lidar" "${pkg_root}"
  copy_path "${PREFIX_ROOT}/include/xgc2_simple_lidar" "${pkg_root}"
  copy_path "${PREFIX_ROOT}/lib/libxgc2_simple_lidar.so" "${pkg_root}"
  copy_path "${PREFIX_ROOT}/lib/libxgc2_simple_lidar_cpu.so" "${pkg_root}"
  copy_path "${PREFIX_ROOT}/lib/pkgconfig/xgc2_simple_lidar.pc" "${pkg_root}"
  copy_path "${PREFIX_ROOT}/lib/xgc2_simple_lidar" "${pkg_root}"
  copy_path "${PREFIX_ROOT}/lib/python3/dist-packages/xgc2_simple_lidar" "${pkg_root}"

  test -f "${pkg_root}${PREFIX}/share/xgc2_simple_lidar/package.xml"
  test -f "${pkg_root}${PREFIX}/share/xgc2_simple_lidar/models/sensor.xacro"
  test -f "${pkg_root}${PREFIX}/share/xgc2_simple_lidar/models/sensor.sdf.xacro"
  test -f "${pkg_root}${PREFIX}/share/xgc2_simple_lidar/cmake/xgc2_simple_lidarConfig.cmake"
  test -f "${pkg_root}${PREFIX}/include/xgc2_simple_lidar/scan_projection.hpp"
  test -f "${pkg_root}${PREFIX}/lib/pkgconfig/xgc2_simple_lidar.pc"
  test -f "${lidar_library}"
  test -f "${cpu_library}"
  test -x "${pkg_root}${PREFIX}/lib/xgc2_simple_lidar/launch_robot.py"
  test -f "${pkg_root}${PREFIX}/lib/python3/dist-packages/xgc2_simple_lidar/configuration.py"

  mkdir -p "${BUILD_DIR}/debian"
  cat > "${BUILD_DIR}/debian/control" <<EOF
Source: xgc-gazebo-classic-scenes
Section: misc
Priority: optional
Maintainer: XGroundControl Maintainers <apt@xgroundcontrol.com>

Package: ${package}
Architecture: any
EOF
  shlibdeps_output="$(
    cd "${BUILD_DIR}"
    dpkg-shlibdeps \
      -O \
      "-l${pkg_root}${PREFIX}/lib" \
      "-l${scene_lib}" \
      "-e${lidar_library}" \
      "-e${cpu_library}" \
      2>"${shlibdeps_stderr}"
  )"
  grep -Ev \
    "^dpkg-shlibdeps: warning: can't extract name and version from library name '(libxgc2_simple_lidar|libxgc2_simple_lidar_cpu|libxgc2_simulation_ros_master|libroscpp|librosconsole|libroscpp_serialization|librostime|libcpp_common|librosconsole_backend_interface|librosconsole_log4cxx|libxmlrpcpp)\\.so'$|^dpkg-shlibdeps: warning: binaries to analyze should already be installed in their package's directory$" \
    "${shlibdeps_stderr}" >"${unexpected_stderr}" || true
  if [[ -s "${unexpected_stderr}" ]]; then
    echo "dpkg-shlibdeps emitted an unexpected lidar warning:" >&2
    cat "${unexpected_stderr}" >&2
    exit 1
  fi
  shlibdeps="${shlibdeps_output#shlibs:Depends=}"
  if [[ "${shlibdeps}" == "${shlibdeps_output}" || -z "${shlibdeps}" ]]; then
    echo "dpkg-shlibdeps did not produce lidar runtime dependencies" >&2
    exit 1
  fi
  if ! grep -Eq '(^|, )libgazebo11([[:space:]]|[(]|,|$)' <<<"${shlibdeps}"; then
    echo "Lidar runtime dependencies do not include libgazebo11" >&2
    exit 1
  fi
  if grep -Eq '(^|, )(cmake|catkin|gazebo-dev|libgazebo11-dev|libeigen3-dev|ros-noetic-message-generation)( |[(,]|$)' \
      <<<"${shlibdeps}"; then
    echo "Lidar runtime dependencies leaked a build-only package" >&2
    exit 1
  fi

  write_control \
    "${pkg_root}" \
    "${package}" \
    "${shlibdeps}, ros-${ROS_DISTRO}-xgc-gazebo-scene (= ${VERSION}), python3, ros-${ROS_DISTRO}-roslaunch, ros-${ROS_DISTRO}-gazebo-ros, ros-${ROS_DISTRO}-roscpp, ros-${ROS_DISTRO}-sensor-msgs, ros-${ROS_DISTRO}-xacro" \
    "CPU/GPU ray simple lidar plugins and reusable sensor xacro for XGC2"
  find "${pkg_root}" -type d -exec chmod 0755 {} +
  find "${pkg_root}" -type f -exec chmod 0644 {} +
  chmod 0755 "${pkg_root}${PREFIX}/lib/xgc2_simple_lidar/launch_robot.py"

  if readelf -d "${lidar_library}" "${cpu_library}" | grep -Eq '(RPATH|RUNPATH)'; then
    echo "Lidar library contains a build-time RPATH/RUNPATH" >&2
    exit 1
  fi
  if LD_LIBRARY_PATH="${pkg_root}${PREFIX}/lib:${scene_lib}:${PREFIX}/lib${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}" \
      ldd "${lidar_library}" "${cpu_library}" | grep -q 'not found'; then
    echo "Lidar library has unresolved shared libraries" >&2
    exit 1
  fi

  fakeroot dpkg-deb --build \
    "${pkg_root}" \
    "${OUTPUT_DIR}/${package}_${VERSION}_${ARCH}.deb" >/dev/null
}

build_rendering_deb() {
  local package="ros-${ROS_DISTRO}-xgc-gazebo-rendering"
  local pkg_root="${BUILD_DIR}/${package}"
  local library="${pkg_root}${PREFIX}/lib/libxgc2_gazebo_rendering.so"
  local shlibdeps_output
  local shlibdeps
  local shlibdeps_stderr="${BUILD_DIR}/rendering-dpkg-shlibdeps.stderr"
  local unexpected_stderr="${BUILD_DIR}/rendering-dpkg-shlibdeps-unexpected.stderr"

  mkdir -p "${pkg_root}"
  copy_path "${PREFIX_ROOT}/share/xgc2_gazebo_rendering" "${pkg_root}"
  copy_path "${PREFIX_ROOT}/lib/libxgc2_gazebo_rendering.so" "${pkg_root}"
  test -f "${pkg_root}${PREFIX}/share/xgc2_gazebo_rendering/package.xml"
  test -f "${library}"

  mkdir -p "${BUILD_DIR}/debian"
  cat > "${BUILD_DIR}/debian/control" <<EOF
Source: xgc-gazebo-classic-scenes
Section: misc
Priority: optional
Maintainer: XGroundControl Maintainers <apt@xgroundcontrol.com>

Package: ${package}
Architecture: any
EOF
  shlibdeps_output="$(
    cd "${BUILD_DIR}"
    dpkg-shlibdeps -O "-l${pkg_root}${PREFIX}/lib" "-e${library}" 2>"${shlibdeps_stderr}"
  )"
  grep -Ev \
    "^dpkg-shlibdeps: warning: can't extract name and version from library name 'libxgc2_gazebo_rendering\\.so'$|^dpkg-shlibdeps: warning: binaries to analyze should already be installed in their package's directory$" \
    "${shlibdeps_stderr}" >"${unexpected_stderr}" || true
  if [[ -s "${unexpected_stderr}" ]]; then
    echo "dpkg-shlibdeps emitted an unexpected rendering warning:" >&2
    cat "${unexpected_stderr}" >&2
    exit 1
  fi
  shlibdeps="${shlibdeps_output#shlibs:Depends=}"
  if [[ "${shlibdeps}" == "${shlibdeps_output}" || -z "${shlibdeps}" ]]; then
    echo "dpkg-shlibdeps did not produce rendering runtime dependencies" >&2
    exit 1
  fi
  if ! grep -Eq '(^|, )libgazebo11([[:space:]]|[(]|,|$)' <<<"${shlibdeps}"; then
    echo "Rendering runtime dependencies do not include libgazebo11" >&2
    exit 1
  fi
  write_control \
    "${pkg_root}" \
    "${package}" \
    "${shlibdeps}" \
    "Gazebo Classic shadow-depth plugin for XGC2"
  find "${pkg_root}" -type d -exec chmod 0755 {} +
  find "${pkg_root}" -type f -exec chmod 0644 {} +
  chmod 0755 "${library}"
  if readelf -d "${library}" | grep -Eq '(RPATH|RUNPATH)'; then
    echo "Rendering library contains a build-time RPATH/RUNPATH" >&2
    exit 1
  fi
  if ! nm -D --defined-only "${library}" | grep -E '[[:space:]]RegisterPlugin$' >/dev/null; then
    echo "Gazebo plugin does not export RegisterPlugin: ${library}" >&2
    exit 1
  fi
  fakeroot dpkg-deb --build \
    "${pkg_root}" \
    "${OUTPUT_DIR}/${package}_${VERSION}_${ARCH}.deb" >/dev/null
}

build_worlds_deb
build_scene_deb
build_lidar_deb
build_rendering_deb

find "${OUTPUT_DIR}" -maxdepth 1 -type f -name '*.deb' -print | sort
