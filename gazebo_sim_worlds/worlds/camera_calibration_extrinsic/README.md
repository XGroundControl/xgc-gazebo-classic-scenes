# camera_calibration_extrinsic

Use this world with an independently configured camera. Verify target dimensions and orientation before calibrating.

[World file](camera_calibration_extrinsic.world)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/camera_calibration_extrinsic/camera_calibration_extrinsic.world" gui:=false paused:=true
```
