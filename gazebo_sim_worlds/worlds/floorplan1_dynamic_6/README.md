# floorplan1_dynamic_6

This world includes moving obstacles. Load the matching scene plugins before starting the simulation.

[World file](floorplan1_dynamic_6.world)

![floorplan1 dynamic 6](preview.png)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/floorplan1_dynamic_6/floorplan1_dynamic_6.world" gui:=false paused:=true
```
