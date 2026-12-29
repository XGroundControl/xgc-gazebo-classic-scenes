# uav6_ugv4_crossing_obstacles

Contains 4 obstacle models. [Geometry manifest](source_manifest.json) gives positions, rotations and scales. Run the formation verifier after editing geometry.

[World file](uav6_ugv4_crossing_obstacles.world)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/uav6_ugv4_crossing_obstacles/uav6_ugv4_crossing_obstacles.world" gui:=false paused:=true
```
