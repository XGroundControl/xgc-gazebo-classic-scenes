# square_box_dynamic_8

This world includes moving obstacles. Load the matching scene plugins before starting the simulation.

[World file](square_box_dynamic_8.world)

![square box dynamic 8](preview.png)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/square_box_dynamic_8/square_box_dynamic_8.world" gui:=false paused:=true
```
