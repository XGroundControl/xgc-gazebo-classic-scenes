#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
DOCKER_IMAGE="${DOCKER_IMAGE:-}"
DOCKER_NETWORK="${DOCKER_NETWORK:-bridge}"
WORK_DIR="${WORK_DIR:-}"
OUTPUT_DIR="${OUTPUT_DIR:-${REPO_ROOT}/debs}"
INSTALL_CHECK="${INSTALL_CHECK:-true}"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --image) DOCKER_IMAGE="$2"; shift 2 ;;
    --network) DOCKER_NETWORK="$2"; shift 2 ;;
    --work-dir) WORK_DIR="$2"; shift 2 ;;
    --output-dir) OUTPUT_DIR="$2"; shift 2 ;;
    --skip-install-check) INSTALL_CHECK=false; shift ;;
    *) echo "unknown argument: $1" >&2; exit 1 ;;
  esac
done
if [[ ! "${DOCKER_IMAGE}" =~ @sha256:[0-9a-f]{64}$ ]]; then
  echo "--image/DOCKER_IMAGE requires the approved immutable Classic/Noetic build image digest" >&2
  exit 1
fi
if [[ -n "${XGC2_APT_OVERLAY_URL:-}" || -n "${XGC2_DEPENDENCY_SET_DIGEST:-}" ]]; then
  [[ "${XGC2_DEPENDENCY_SET_DIGEST:-}" =~ ^[0-9a-f]{64}$ ]] || { echo "Invalid dependency set digest" >&2; exit 2; }
fi
: "${XGC2_PYTHON_EXECUTABLE:?select the image Python interpreter >=3.8 explicitly}"
[[ "${XGC2_PYTHON_EXECUTABLE}" == /* ]]
if [[ -z "${WORK_DIR}" ]]; then WORK_DIR="$(mktemp -d -t xgc2-scenes-build.XXXXXX)"; fi
mkdir -p "${WORK_DIR}" "${OUTPUT_DIR}"
WORK_DIR="$(realpath "${WORK_DIR}")"
case "${WORK_DIR}/" in
  "${REPO_ROOT}/"*) echo "Build work directory must be outside the source/runner workspace" >&2; exit 1 ;;
esac
"${SCRIPT_DIR}/check_package_compliance.sh" --index-only
docker pull "${DOCKER_IMAGE}"
docker run --rm --network "${DOCKER_NETWORK}" \
  -e SOURCE_DATE_EPOCH -e XGC2_APT_SOURCE_URL \
  -e XGC2_APT_OVERLAY_URL="${XGC2_APT_OVERLAY_URL:-}" \
  -e XGC2_DEPENDENCY_SET_DIGEST="${XGC2_DEPENDENCY_SET_DIGEST:-}" \
  -e XGC2_PYTHON_EXECUTABLE \
  -e DEBIAN_FRONTEND=noninteractive -e INSTALL_CHECK="${INSTALL_CHECK}" \
  -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" \
  -v "${REPO_ROOT}:/workspace/gazebo-sim-scenes:ro" \
  -v "${WORK_DIR}:/workspace/work" "${DOCKER_IMAGE}" bash -lc '
    set -euo pipefail
    trap '\''chown -R "${HOST_UID}:${HOST_GID}" /workspace/work'\'' EXIT
    unset DISPLAY WAYLAND_DISPLAY
    export SETUPTOOLS_USE_DISTUTILS=stdlib
    export CC=/usr/bin/clang-10 CXX=/usr/bin/clang++-10
    set +u
    source /opt/ros/noetic/setup.bash
    set -u
    test "$(. /etc/os-release; printf "%s" "$VERSION_CODENAME")" = focal
    for package in libassimp-dev libpugixml-dev libsdformat9-dev; do
      dpkg-query -W -f="\${Status}" "${package}" 2>/dev/null \
        | grep -Fxq "install ok installed" \
        || { echo "Build image is missing required package: ${package}" >&2; exit 1; }
    done
    cmake --version
    "${XGC2_PYTHON_EXECUTABLE}" -c "import sys; assert sys.version_info >= (3, 8)"
    printf "#include <span>\nint main(){int a[1]{};return std::span<int>(a).size()!=1;}\n" > /workspace/work/toolchain.cpp
    "${CXX}" -std=c++20 -fsyntax-only /workspace/work/toolchain.cpp
    # The image supplies third-party tools/official ROS. XGC2 products are
    # resolved here from production or the explicit release-train overlay.
    bash /workspace/gazebo-sim-scenes/.xgc2/scripts/product-apt.sh focal
    apt-get update -o Dir::Etc::sourcelist=sources.list.d/xgc2.list -o Dir::Etc::sourceparts="-"
    sdk=/workspace/gazebo-sim-scenes/.xgc2/scripts/sdk-version.sh
    math_version="$(bash "$sdk" libxgc-math-scene-dev focal)"
    xrpc_version="$(bash "$sdk" libxgc-xrpc-dev focal)"
    hold_version="$(bash "$sdk" libxgc-chassis-hold-dev focal)"
    apt-get install -y --no-install-recommends \
      "libxgc-xrpc-dev=$xrpc_version" "python3-xgc-xrpc=$xrpc_version" \
      "libxgc-chassis-hold-dev=$hold_version" "libxgc-math-scene-dev=$math_version" ros-noetic-xgc-geometry-msgs=2.0.0-4
    for package in libxgc-xrpc-dev python3-xgc-xrpc libxgc-xrpc3; do
      test "$(dpkg-query -W -f="\${Version}" "$package")" = "$xrpc_version"
    done
    for package in libxgc-chassis-hold-dev libxgc-chassis-hold2; do
      test "$(dpkg-query -W -f="\${Version}" "$package")" = "$hold_version"
    done
    test "$(dpkg-query -W -f="\${Version}" ros-noetic-xgc-geometry-msgs)" = "2.0.0-4"
    test "$(dpkg-query -W -f="\${Version}" libxgc-math-scene-dev)" = "$math_version"
    /usr/lib/xgc/xrpc/python/bin/python3 -c "from xgc_xrpc.http import Client; import yaml; import rospy"
    cd /workspace/gazebo-sim-scenes
    CPP_QUALITY_WORK_DIR=/workspace/work/cpp-quality .xgc2/scripts/check_cpp_quality.sh
    rm -rf /workspace/work/src /workspace/work/build /workspace/work/devel /workspace/work/install-root /workspace/work/debs
    mkdir -p /workspace/work/src/xgc2_gazebo_sim_scenes
    rsync -a --delete --exclude=.git --exclude=.work --exclude=.ci --exclude=debs /workspace/gazebo-sim-scenes/ /workspace/work/src/xgc2_gazebo_sim_scenes/
    cd /workspace/work/src/xgc2_gazebo_sim_scenes
    python3 gazebo_sim_worlds/tools/catalog.py gazebo_sim_worlds/worlds/catalog
    .xgc2/scripts/check_package_compliance.sh --assets-only
    python3 gazebo_sim_worlds/test/verify_formation_scenes.py
    python3 gazebo_sim_worlds/test/verify_calibration_targets.py
    cd /workspace/work
    DESTDIR=/workspace/work/install-root catkin_make install -j2 -l2 -DCMAKE_INSTALL_PREFIX=/opt/ros/noetic \
      -DCMAKE_C_COMPILER="${CC}" -DCMAKE_CXX_COMPILER="${CXX}" -DPYTHON_EXECUTABLE="${XGC2_PYTHON_EXECUTABLE}" -DCMAKE_SKIP_INSTALL_RPATH=ON -DCATKIN_ENABLE_TESTING=OFF
    /workspace/gazebo-sim-scenes/.xgc2/scripts/package_debs.sh --install-root /workspace/work/install-root --output-dir /workspace/work/debs
    if [[ "${INSTALL_CHECK}" == "true" ]]; then
      apt-get install -y --no-install-recommends /workspace/work/debs/*.deb
      /workspace/gazebo-sim-scenes/.xgc2/scripts/check_installed_packages.sh
    fi
  '
# Copy as the invoking identity: no root-owned artifacts in GITHUB_WORKSPACE.
cp "${WORK_DIR}"/debs/*.deb "${OUTPUT_DIR}/"
find "${OUTPUT_DIR}" -maxdepth 1 -type f -name '*.deb' -print | sort
