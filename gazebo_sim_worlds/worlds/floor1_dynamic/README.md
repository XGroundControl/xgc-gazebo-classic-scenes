# floor1_dynamic

This world includes moving obstacles. Load the matching scene plugins before starting the simulation.

[World file](floor1_dynamic.world)

![floor1 dynamic](preview.png)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/floor1_dynamic/floor1_dynamic.world" gui:=false paused:=true
```
