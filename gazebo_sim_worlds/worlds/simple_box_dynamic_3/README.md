# simple_box_dynamic_3

This world includes moving obstacles. Load the matching scene plugins before starting the simulation.

[World file](simple_box_dynamic_3.world)

![simple box dynamic 3](preview.png)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/simple_box_dynamic_3/simple_box_dynamic_3.world" gui:=false paused:=true
```
