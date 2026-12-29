# ugv4_figure_eight_scout_obstacles

Contains 10 obstacle models. [Geometry manifest](source_manifest.json) gives positions, rotations and scales. Run the formation verifier after editing geometry.

[World file](ugv4_figure_eight_scout_obstacles.world)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/ugv4_figure_eight_scout_obstacles/ugv4_figure_eight_scout_obstacles.world" gui:=false paused:=true
```
