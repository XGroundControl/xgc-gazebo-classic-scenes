# corridor_dynamic_9

This world includes moving obstacles. Load the matching scene plugins before starting the simulation.

[World file](corridor_dynamic_9.world)

![corridor dynamic 9](preview.png)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/corridor_dynamic_9/corridor_dynamic_9.world" gui:=false paused:=true
```
