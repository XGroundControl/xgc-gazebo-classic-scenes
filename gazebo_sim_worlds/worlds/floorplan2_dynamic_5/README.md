# floorplan2_dynamic_5

This world includes moving obstacles. Load the matching scene plugins before starting the simulation.

[World file](floorplan2_dynamic_5.world)

![floorplan2 dynamic 5](preview.png)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/floorplan2_dynamic_5/floorplan2_dynamic_5.world" gui:=false paused:=true
```
