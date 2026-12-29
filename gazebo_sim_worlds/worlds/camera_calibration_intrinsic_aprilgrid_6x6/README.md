# camera_calibration_intrinsic_aprilgrid_6x6

Use this world with an independently configured camera. Verify target dimensions and orientation before calibrating.

[World file](camera_calibration_intrinsic_aprilgrid_6x6.world)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/camera_calibration_intrinsic_aprilgrid_6x6/camera_calibration_intrinsic_aprilgrid_6x6.world" gui:=false paused:=true
```
