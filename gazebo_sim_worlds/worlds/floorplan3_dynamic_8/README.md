# floorplan3_dynamic_8

This world includes moving obstacles. Load the matching scene plugins before starting the simulation.

[World file](floorplan3_dynamic_8.world)

![floorplan3 dynamic 8](preview.png)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/floorplan3_dynamic_8/floorplan3_dynamic_8.world" gui:=false paused:=true
```
