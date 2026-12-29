# tunnel_dynamic_1

This world includes moving obstacles. Load the matching scene plugins before starting the simulation.

[World file](tunnel_dynamic_1.world)

![tunnel dynamic 1](preview.png)

```bash
roslaunch gazebo_ros empty_world.launch world_name:="$(rospack find gazebo_sim_worlds)/worlds/tunnel_dynamic_1/tunnel_dynamic_1.world" gui:=false paused:=true
```
