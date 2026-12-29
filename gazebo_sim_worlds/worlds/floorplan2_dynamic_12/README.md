# floorplan2_dynamic_12

This world includes moving obstacles. Load the matching scene plugins before starting the simulation.

[World file](floorplan2_dynamic_12.world)

![floorplan2 dynamic 12](preview.png)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/floorplan2_dynamic_12/floorplan2_dynamic_12.world" gui:=false paused:=true
```
