# square_dynamic_7

This world includes moving obstacles. Load the matching scene plugins before starting the simulation.

[World file](square_dynamic_7.world)

![square dynamic 7](preview.png)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/square_dynamic_7/square_dynamic_7.world" gui:=false paused:=true
```
