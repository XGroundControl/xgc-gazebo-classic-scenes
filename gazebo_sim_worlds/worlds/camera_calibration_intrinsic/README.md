# camera_calibration_intrinsic

Use this world with an independently configured camera. Verify target dimensions and orientation before calibrating.

[World file](camera_calibration_intrinsic.world)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/camera_calibration_intrinsic/camera_calibration_intrinsic.world" gui:=false paused:=true
```
