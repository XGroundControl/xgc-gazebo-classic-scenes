# uav6_knot_obstacles

Contains 16 obstacle models. [Geometry manifest](source_manifest.json) gives positions, rotations and scales. Run the formation verifier after editing geometry.

[World file](uav6_knot_obstacles.world)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/uav6_knot_obstacles/uav6_knot_obstacles.world" gui:=false paused:=true
```
